import AppKit

/// Popover content. A cell-based NSTableView draws every row with one shared
/// cell per column and only asks for visible rows, so cost doesn't grow with
/// the process count. Built on open and thrown away on close.
/// Filtering is type-to-filter into a label: an editable text field loads
/// AppKit's text system (~10 MB that never unloads).
@MainActor
final class Panel: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private let table = NSTableView()
    private let filterLabel = NSTextField(labelWithString: "")
    private var filter = ""
    private var all: [ProcInfo] = []
    private var rows: [ProcInfo] = []

    override func loadView() {
        let size = NSSize(width: 560, height: 480)
        let root = NSView(frame: NSRect(origin: .zero, size: size))

        filterLabel.frame = NSRect(x: 10, y: size.height - 30, width: size.width - 20, height: 20)
        filterLabel.autoresizingMask = [.width, .minYMargin]
        showFilter()

        let digits = NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        // Widths plus 6pt gaps fill the 540pt scroll view, leaving room for a legacy scroller.
        for (id, title, width) in [("name", "Name", 190.0), ("pid", "PID", 55), ("memory", "Memory", 70),
                                   ("ports", "Ports", 90), ("audio", "Audio", 44), ("kill", "", 36)] {
            let col = NSTableColumn(identifier: .init(id))
            col.title = title
            col.width = width
            if id == "kill" {
                let button = NSButtonCell()
                button.isBordered = false
                button.attributedTitle = NSAttributedString(string: "Kill", attributes: [.foregroundColor: NSColor.systemRed])
                button.target = self
                button.action = #selector(kill)
                col.dataCell = button
            } else {
                col.sortDescriptorPrototype = NSSortDescriptor(key: id, ascending: id == "name")
                let cell = col.dataCell as? NSTextFieldCell
                cell?.lineBreakMode = .byTruncatingTail
                if id == "pid" || id == "memory" { cell?.font = digits; cell?.alignment = .right }
            }
            table.addTableColumn(col)
        }
        // No alternating row colors: measured at +16 MB on its own.
        table.gridStyleMask = .solidHorizontalGridLineMask
        table.intercellSpacing = NSSize(width: 6, height: 2)
        table.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        table.selectionHighlightStyle = .none
        table.refusesFirstResponder = true
        table.dataSource = self
        table.delegate = self
        table.sortDescriptors = [NSSortDescriptor(key: "memory", ascending: false)]

        let scroll = NSScrollView(frame: NSRect(x: 10, y: 10, width: size.width - 20, height: size.height - 54))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.documentView = table

        root.addSubview(filterLabel)
        root.addSubview(scroll)
        view = root
        preferredContentSize = size
    }

    /// Type-to-filter. Returns false when Esc is pressed with no filter, meaning "close".
    func handleKey(_ event: NSEvent) -> Bool {
        switch event.keyCode {
        case 53: // Esc
            if filter.isEmpty { return false }
            filter = ""
        case 51: // Backspace
            guard !filter.isEmpty else { return true }
            filter.removeLast()
        default:
            guard let chars = event.characters, !chars.isEmpty,
                  event.modifierFlags.isDisjoint(with: [.command, .control]),
                  chars.unicodeScalars.allSatisfy({ $0.value >= 32 && $0.value != 127 }) else { return true }
            filter += chars.lowercased()
        }
        showFilter()
        apply()
        return true
    }

    private func showFilter() {
        filterLabel.stringValue = filter.isEmpty ? "Type to filter by name, PID or port · Esc to close" : "Filter: \(filter)"
        filterLabel.textColor = filter.isEmpty ? .secondaryLabelColor : .labelColor
    }

    func update(_ procs: [ProcInfo]) {
        all = procs
        apply()
    }

    private func apply() {
        let q = filter
        rows = q.isEmpty ? all : all.filter {
            $0.name.lowercased().contains(q) || String($0.pid) == q || $0.ports.contains { String($0) == q }
        }
        let sort = table.sortDescriptors.first
        let key = sort?.key ?? "memory"
        let asc = sort?.ascending ?? false
        rows.sort { a, b in
            let order: ComparisonResult
            switch key {
            case "name": order = asciiCompare(a.name, b.name)
            case "pid": order = a.pid < b.pid ? .orderedAscending : a.pid > b.pid ? .orderedDescending : .orderedSame
            case "ports": order = (a.ports.first ?? .max) < (b.ports.first ?? .max) ? .orderedAscending
                : (a.ports.first ?? .max) > (b.ports.first ?? .max) ? .orderedDescending : .orderedSame
            case "audio": order = a.audioText.count < b.audioText.count ? .orderedAscending
                : a.audioText.count > b.audioText.count ? .orderedDescending : .orderedSame
            default: order = a.memory < b.memory ? .orderedAscending : a.memory > b.memory ? .orderedDescending : .orderedSame
            }
            // Tie-break on PID so rows don't jump between refreshes.
            if order == .orderedSame { return a.pid < b.pid }
            return asc == (order == .orderedAscending)
        }
        table.reloadData()
    }

    /// Byte-wise, ASCII case-folded. caseInsensitiveCompare loads ICU's
    /// Unicode tables, which process names don't need.
    private func asciiCompare(_ a: String, _ b: String) -> ComparisonResult {
        func fold(_ c: UInt8) -> UInt8 { c >= 65 && c <= 90 ? c + 32 : c }
        var ia = a.utf8.makeIterator(), ib = b.utf8.makeIterator()
        while true {
            switch (ia.next().map(fold), ib.next().map(fold)) {
            case (nil, nil): return .orderedSame
            case (nil, _): return .orderedAscending
            case (_, nil): return .orderedDescending
            case let (x?, y?) where x != y: return x < y ? .orderedAscending : .orderedDescending
            default: continue
            }
        }
    }

    /// Set by the dropdown, which owns the window and decides what happens around the alert.
    var onKill: ((pid_t, String) -> Void)?

    @objc private func kill() {
        let i = table.clickedRow
        guard rows.indices.contains(i), let onKill else { return }
        let (pid, name) = (rows[i].pid, rows[i].name)
        // Return from the table's action before the modal alert runs.
        DispatchQueue.main.async { onKill(pid, name) }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }

    func tableView(_ tableView: NSTableView, objectValueFor col: NSTableColumn?, row: Int) -> Any? {
        guard rows.indices.contains(row) else { return nil }
        let p = rows[row]
        switch col?.identifier.rawValue {
        case "name": return p.name
        case "pid": return String(p.pid)
        case "memory": return p.memoryText
        case "ports": return p.portsText
        case "audio": return p.audioText
        default: return nil
        }
    }

    func tableView(_ tableView: NSTableView, sortDescriptorsDidChange old: [NSSortDescriptor]) { apply() }
}
