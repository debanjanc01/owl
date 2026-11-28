import AppKit

/// Borderless panels can't take keyboard focus by default. Keys go straight
/// to the window (nothing in it accepts first responder) and on to the Panel's
/// type-to-filter handler.
final class DropdownPanel: NSPanel {
    var onKey: ((NSEvent) -> Void)?
    override var canBecomeKey: Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }
}

/// Runs in its own short-lived process (`ProcBar --dropdown x y`). Everything
/// the table loads dies with the process, so the menu bar agent never grows.
/// Closing is just exit(0).
@MainActor
final class Dropdown: NSObject, NSWindowDelegate {
    private let scanner = ProcessScanner()
    private let panel = Panel()
    private var window: DropdownPanel?
    private var timer: Timer?
    private var parentWatch: DispatchSourceProcess?
    private var prompting = false

    /// `anchor` is the bottom-left of the menu bar icon, in screen coordinates.
    func show(below anchor: NSPoint) {
        // Don't outlive the agent.
        let watch = DispatchSource.makeProcessSource(identifier: getppid(), eventMask: .exit, queue: .main)
        watch.setEventHandler { exit(0) }
        watch.resume()
        parentWatch = watch

        let size = panel.view.frame.size
        let screen = (NSScreen.screens.first { $0.frame.contains(anchor) } ?? NSScreen.main)?.visibleFrame ?? .zero
        let x = min(max(anchor.x, screen.minX), screen.maxX - size.width)
        let w = DropdownPanel(contentRect: NSRect(x: x, y: anchor.y - size.height, width: size.width, height: size.height),
                              styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        w.isReleasedWhenClosed = false
        // Panels hide whenever their app isn't frontmost, which a menu bar app never is.
        w.hidesOnDeactivate = false
        w.level = .popUpMenu
        w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        w.backgroundColor = .windowBackgroundColor
        w.hasShadow = true
        w.contentViewController = panel
        w.delegate = self
        w.onKey = { [weak self] event in
            if self?.panel.handleKey(event) == false { exit(0) }
        }
        panel.onKill = { [weak self] pid, name in self?.confirmKill(pid: pid, name: name) }
        window = w

        tick()
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        t.tolerance = 0.2
        RunLoop.main.add(t, forMode: .common)
        timer = t
        w.makeKeyAndOrderFront(nil)
    }

    /// Clicking anywhere else closes the dropdown, like a menu.
    func windowDidResignKey(_ notification: Notification) {
        if !prompting { exit(0) }
    }

    /// The alert takes focus from the panel, which would otherwise exit the
    /// process under it. Hide the panel, ask, then go.
    private func confirmKill(pid: pid_t, name: String) {
        prompting = true
        timer?.invalidate()
        window?.orderOut(nil)
        Killer.confirmAndKill(pid: pid, name: name)
        exit(0)
    }

    private func tick() {
        let audio = AudioMonitor.snapshot()
        var procs = scanner.scan(includePorts: true)
        for i in procs.indices {
            procs[i].recording = audio.recording.contains(procs[i].pid)
            procs[i].playing = audio.playing.contains(procs[i].pid)
        }
        panel.update(procs)
    }
}
