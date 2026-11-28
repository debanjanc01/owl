import AppKit
import Darwin

enum Killer {
    /// Asks before sending a signal. Refuses PID 0/1 and ProcBar itself.
    @MainActor
    static func confirmAndKill(pid: pid_t, name: String) {
        guard pid > 1, pid != getpid() else { return }
        // A menu bar app is never frontmost on its own; without this the alert opens behind other windows.
        NSApp.activate()
        let alert = NSAlert()
        alert.messageText = "Quit \(name)?"
        alert.informativeText = "PID \(pid). Quit asks it to exit cleanly; Force Kill ends it immediately."
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Force Kill")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn: send(SIGTERM, pid: pid, name: name)
        case .alertSecondButtonReturn: send(SIGKILL, pid: pid, name: name)
        default: break
        }
    }

    @MainActor
    private static func send(_ sig: Int32, pid: pid_t, name: String) {
        guard kill(pid, sig) != 0 else { return }
        let alert = NSAlert()
        alert.messageText = "Couldn't signal \(name)"
        alert.informativeText = String(cString: strerror(errno))
        alert.runModal()
    }
}
