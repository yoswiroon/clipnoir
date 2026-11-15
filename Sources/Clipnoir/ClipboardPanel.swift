import AppKit
import Carbon
import ClipnoirCore
import QuartzCore

@MainActor
final class ClipboardPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private let items = PreviewItem.fakeItems(count: 500)
    private var filtered: [PreviewItem] = []
    private let banner = NSTextField(labelWithString: "Grant Accessibility to paste automatically")
    private let search = NSSearchField()
    private let table = NSTableView()
    private let preview = NSTextField(wrappingLabelWithString: "")

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init() {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 460),
                   styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Clipnoir"
        titleVisibility = .hidden
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        search.placeholderString = "Search"
        search.delegate = self
        search.sendsSearchStringImmediately = true
        table.addTableColumn(NSTableColumn(identifier: NSUserInterfaceItemIdentifier("preview")))
        table.headerView = nil
        table.rowHeight = 48
        table.dataSource = self
        table.delegate = self
        table.allowsEmptySelection = false
        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        let left = NSStackView(views: [search, scroll])
        left.orientation = .vertical
        left.alignment = .leading
        left.spacing = 10
        let right = NSView()
        preview.translatesAutoresizingMaskIntoConstraints = false
        right.addSubview(preview)
        let root = NSStackView(views: [left, right])
        root.orientation = .horizontal
        root.alignment = .top
        root.spacing = 20
        root.edgeInsets = NSEdgeInsets(top: 20, left: 16, bottom: 16, right: 16)
        banner.textColor = .systemOrange
        banner.isHidden = PasteEngine.trusted
        let outer = NSStackView(views: [banner, root])
        outer.orientation = .vertical
        outer.alignment = .leading
        outer.spacing = 0
        contentView = outer
        root.translatesAutoresizingMaskIntoConstraints = false
        root.widthAnchor.constraint(equalTo: outer.widthAnchor).isActive = true
        banner.leadingAnchor.constraint(equalTo: outer.leadingAnchor, constant: 16).isActive = true
        for view in [search, scroll, left, right] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            left.widthAnchor.constraint(equalToConstant: 340),
            left.heightAnchor.constraint(equalTo: root.heightAnchor, constant: -36),
            search.widthAnchor.constraint(equalTo: left.widthAnchor),
            scroll.widthAnchor.constraint(equalTo: left.widthAnchor),
            right.heightAnchor.constraint(equalTo: left.heightAnchor),
            preview.leadingAnchor.constraint(equalTo: right.leadingAnchor),
            preview.trailingAnchor.constraint(equalTo: right.trailingAnchor),
            preview.topAnchor.constraint(equalTo: right.topAnchor)
        ])
        applyFilter()
    }

    func prepareOffscreen() {
        contentView?.layoutSubtreeIfNeeded()
        displayIfNeeded()
    }

    func present() {
        banner.isHidden = PasteEngine.trusted
        let cursor = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main
        if let visible = screen?.visibleFrame {
            var rect = frame
            rect.size.width = min(720, visible.width)
            rect.size.height = min(460, visible.height)
            rect.origin.x = max(visible.minX, min(cursor.x, visible.maxX - rect.width))
            rect.origin.y = max(visible.minY, min(cursor.y - rect.height, visible.maxY - rect.height))
            setFrame(rect, display: false)
        }
        makeKeyAndOrderFront(nil)
        makeFirstResponder(search)
        contentView?.layoutSubtreeIfNeeded()
        displayIfNeeded()
    }

    override func resignKey() {
        super.resignKey()
        orderOut(nil)
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            switch Int(event.keyCode) {
            case kVK_UpArrow, kVK_DownArrow:
                if !filtered.isEmpty {
                    let delta = Int(event.keyCode) == kVK_UpArrow ? -1 : 1
                    let row = max(0, min(filtered.count - 1, table.selectedRow + delta))
                    table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    table.scrollRowToVisible(row)
                }
                return
            case kVK_Return, kVK_ANSI_KeypadEnter:
                let start = CACurrentMediaTime()
                guard filtered.indices.contains(table.selectedRow) else { return }
                let copied = PasteEngine.copy(filtered[table.selectedRow].preview)
                if event.modifierFlags.contains(.command) {
                    orderOut(nil)
                } else if !PasteEngine.trusted {
                    banner.isHidden = false
                } else if copied {
                    orderOut(nil)
                    _ = PasteEngine.post(start: start)
                }
                return
            case kVK_Escape:
                if search.stringValue.isEmpty { orderOut(nil) }
                else { search.stringValue = ""; applyFilter() }
                return
            default: break
            }
        }
        super.sendEvent(event)
    }

    func controlTextDidChange(_ notification: Notification) { applyFilter() }

    private func applyFilter() {
        let query = search.stringValue
        filtered = query.isEmpty ? items : items.filter { $0.preview.range(of: query, options: .caseInsensitive) != nil }
        table.reloadData()
        if !filtered.isEmpty { table.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false) }
        updatePreview()
    }

    func numberOfRows(in tableView: NSTableView) -> Int { filtered.count }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("row")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: identifier, owner: self) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = identifier
            let text = NSTextField(labelWithString: "")
            text.lineBreakMode = .byTruncatingTail
            let secondary = NSTextField(labelWithString: "")
            secondary.font = .systemFont(ofSize: 11)
            secondary.textColor = .secondaryLabelColor
            secondary.tag = 2
            let stack = NSStackView(views: [text, secondary])
            stack.orientation = .vertical
            stack.alignment = .leading
            stack.spacing = 3
            stack.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(stack)
            cell.textField = text
            NSLayoutConstraint.activate([
                stack.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 6),
                stack.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -6),
                stack.centerYAnchor.constraint(equalTo: cell.centerYAnchor)
            ])
        }
        cell.textField?.stringValue = filtered[row].preview
        (cell.viewWithTag(2) as? NSTextField)?.stringValue = "Text · Synthetic item \(filtered[row].id + 1)"
        return cell
    }

    func tableViewSelectionDidChange(_ notification: Notification) { updatePreview() }
    private func updatePreview() {
        preview.stringValue = filtered.indices.contains(table.selectedRow) ? filtered[table.selectedRow].preview : "No results"
    }
}
