import Darwin

/// Private but long-standing libsystem call: the app macOS holds responsible
/// for a process, e.g. Safari for WebKit's GPU and WebContent helpers.
@_silgen_name("responsibility_get_pid_responsible_for_pid")
private func responsiblePid(_ pid: pid_t) -> pid_t

struct ProcInfo {
    let pid: pid_t
    var name: String
    let memory: UInt64
    let ports: [UInt16]
    var recording = false
    var playing = false

    var portsText: String { ports.map(String.init).joined(separator: ", ") }
    var audioText: String { (recording ? "🎤" : "") + (playing ? "🔊" : "") }

    var memoryText: String {
        if memory >= 1 << 30 { let tenths = (memory * 10) >> 30; return "\(tenths / 10).\(tenths % 10) GB" }
        if memory >= 1 << 20 { return "\(memory >> 20) MB" }
        return "\(memory >> 10) KB"
    }
}

/// Reads process data straight from libproc. No ps/lsof, no text parsing.
/// Buffers are kept between scans so a sweep allocates almost nothing.
final class ProcessScanner {
    private var pids = [pid_t](repeating: 0, count: 1024)
    private var fds = [proc_fdinfo](repeating: proc_fdinfo(), count: 128)
    private var pathBuf = [CChar](repeating: 0, count: 4096) // PROC_PIDPATHINFO_MAXSIZE

    func scan(includePorts: Bool) -> [ProcInfo] {
        var count = listPids()
        while count >= pids.count {
            pids = [pid_t](repeating: 0, count: pids.count * 2)
            count = listPids()
        }

        var out: [ProcInfo] = []
        out.reserveCapacity(count)
        for i in 0..<count where pids[i] > 0 {
            let pid = pids[i]
            guard let name = name(pid) else { continue }
            out.append(ProcInfo(
                pid: pid,
                name: name,
                memory: footprint(pid),
                ports: includePorts ? listeningPorts(pid) : []
            ))
        }
        nameHelpersAfterTheirApps(&out)
        return out
    }

    /// "com.apple.WebKit.GPU" → "Safari · WebKit.GPU". Only for XPC services and
    /// processes inside the app's own bundle, so a CLI tool started from a
    /// terminal isn't labelled with the terminal's name.
    private func nameHelpersAfterTheirApps(_ procs: inout [ProcInfo]) {
        var names: [pid_t: String] = [:]
        for p in procs { names[p.pid] = p.name }
        var appRoots: [pid_t: Substring?] = [:]

        for i in procs.indices {
            let pid = procs[i].pid
            let owner = responsiblePid(pid)
            guard owner > 0, owner != pid, let app = names[owner] else { continue }
            if appRoots[owner] == nil {
                // ".../Safari.app/Contents/MacOS/Safari" → ".../Safari.app/"
                appRoots[owner] = path(owner).flatMap { p in p.range(of: ".app/").map { p[..<$0.upperBound] } }
            }
            guard let root = appRoots[owner] ?? nil, let own = path(pid),
                  own.hasPrefix(root) || own.contains(".xpc/") else { continue }
            let helper = procs[i].name.hasPrefix("com.apple.") ? String(procs[i].name.dropFirst(10)) : procs[i].name
            procs[i].name = "\(app) · \(helper)"
        }
    }

    private func path(_ pid: pid_t) -> String? {
        guard proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count)) > 0 else { return nil }
        return String(cString: pathBuf)
    }

    private func listPids() -> Int {
        Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
    }

    /// Same lookup proc_name() does, without its extra syscall: the full name,
    /// falling back to the 16-char comm (the only thing readable for some
    /// processes owned by other users).
    private func name(_ pid: pid_t) -> String? {
        var info = proc_bsdinfo()
        if proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, Int32(MemoryLayout<proc_bsdinfo>.size)) > 0 {
            let full = cString(info.pbi_name)
            return full.isEmpty ? cString(info.pbi_comm) : full
        }
        var short = proc_bsdshortinfo()
        guard proc_pidinfo(pid, PROC_PIDT_SHORTBSDINFO, 0, &short, Int32(MemoryLayout<proc_bsdshortinfo>.size)) > 0 else { return nil }
        return cString(short.pbsi_comm)
    }

    private func cString<T>(_ tuple: T) -> String {
        withUnsafeBytes(of: tuple) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }

    private func footprint(_ pid: pid_t) -> UInt64 {
        var ri = rusage_info_current()
        let rc = withUnsafeMutablePointer(to: &ri) {
            $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(pid, RUSAGE_INFO_CURRENT, $0)
            }
        }
        return rc == 0 ? ri.ri_phys_footprint : 0
    }

    private func listeningPorts(_ pid: pid_t) -> [UInt16] {
        let stride = MemoryLayout<proc_fdinfo>.stride
        var bytes = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride)))
        while bytes >= fds.count * stride {
            fds = [proc_fdinfo](repeating: proc_fdinfo(), count: fds.count * 2)
            bytes = Int(proc_pidinfo(pid, PROC_PIDLISTFDS, 0, &fds, Int32(fds.count * stride)))
        }
        guard bytes > 0 else { return [] }

        var ports: [UInt16] = []
        var si = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        for i in 0..<(bytes / stride) where fds[i].proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
            guard proc_pidfdinfo(pid, fds[i].proc_fd, PROC_PIDFDSOCKETINFO, &si, size) == size,
                  si.psi.soi_kind == SOCKINFO_TCP,
                  si.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN else { continue }
            let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: si.psi.soi_proto.pri_tcp.tcpsi_ini.insi_lport))
            if !ports.contains(port) { ports.append(port) }
        }
        return ports.sorted()
    }
}
