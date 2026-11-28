import AppKit

/// The menu bar agent: the icon and a 5s mic check, nothing else. The
/// dropdown runs as a child process (see Dropdown.swift) so the agent never
/// loads the table and stays at the AppKit floor.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private var timer: Timer?
    private var micActive: Bool?
    private var child: pid_t = 0
    private var childWatch: DispatchSourceProcess?
    private var childExited = Date.distantPast

    func applicationDidFinishLaunching(_ note: Notification) {
        item.button?.target = self
        item.button?.action = #selector(toggle)
        tick()
        let t = Timer(timeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    @objc private func toggle() {
        if child > 0 { Darwin.kill(child, SIGTERM); return }
        // A click on the icon can close an open dropdown (it loses focus and
        // exits) just before this action runs. Don't reopen it straight away.
        guard Date().timeIntervalSince(childExited) > 0.3 else { return }
        guard let frame = item.button?.window?.frame, let exe = Bundle.main.executablePath else { return }

        var pid: pid_t = 0
        let args = [exe, "--dropdown", String(Double(frame.minX)), String(Double(frame.minY))]
        var argv = args.map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        guard posix_spawn(&pid, exe, nil, nil, &argv, environ) == 0 else { return }
        child = pid

        // kqueue tells us when it exits; no polling.
        let watch = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
        watch.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                waitpid(pid, nil, 0)
                self?.child = 0
                self?.childExited = Date()
                self?.childWatch?.cancel()
                self?.childWatch = nil
            }
        }
        watch.resume()
        childWatch = watch
    }

    private func tick() {
        let on = !AudioMonitor.snapshot().recording.isEmpty
        guard on != micActive else { return }
        micActive = on
        // 15pt is ~15% larger than the 13pt default, which reads too small in the menu bar.
        item.button?.image = NSImage(systemSymbolName: on ? "mic.fill" : "cpu", accessibilityDescription: "ProcBar")?
            .withSymbolConfiguration(.init(pointSize: 15, weight: .regular))
        item.button?.contentTintColor = on ? .systemOrange : nil
    }
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    let args = CommandLine.arguments
    if args.count == 4, args[1] == "--dropdown", let x = Double(args[2]), let y = Double(args[3]) {
        let dropdown = Dropdown()
        dropdown.show(below: NSPoint(x: x, y: y))
        withExtendedLifetime(dropdown) { app.run() }
    } else {
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
