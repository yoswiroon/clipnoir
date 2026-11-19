import AppKit
import Carbon
import ClipnoirCore
import OSLog
import QuartzCore

@MainActor
final class ClipboardPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private enum Notice {
        case pinLimit
        case confirmDelete(ItemID, deadline: CFTimeInterval)

        var message: String {
            switch self {
            case .pinLimit:
                String(localized: "Can’t pin: pinned items would exceed 1 GB.", comment: "Footer notice for the pinned history size limit")
            case .confirmDelete:
                String(localized: "Press ⌥⌫ again to delete this pinned item.", comment: "Footer notice before deleting a pinned history item")
            }
        }
    }
    private static let pinDragType = NSPasteboard.PasteboardType("io.github.yoswiroon.clipnoir.pin-reorder")
    private let model: HistoryModel
    private let checkNow: () -> Void
    private let forceUntrusted: Bool
    private var trusted: Bool { !forceUntrusted && PasteEngine.trusted }
    private let search = NSSearchField()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let header = CenteredLabel(labelWithString: "")
    private let preview = NSView()
    private let empty = NSTextField(wrappingLabelWithString: "")
    private let banner = PanelBaseView()
    private let root = NSView()
    private let columnLine = NSBox()
    private let headerLine = NSBox()
    private let footer = NSView(frame: NSRect(x: 16, y: 0, width: 688, height: 32))
    private let primaryHint = CenteredLabel(labelWithString: "")
    private let pinHint = CenteredLabel(labelWithString: String(localized: "Pin", comment: "Pin key hint"))
    private let footerNotice = CenteredLabel(labelWithString: "")
    private var footerHints: [(key: CenteredLabel, action: CenteredLabel)] = []
    private var copyHint: (key: CenteredLabel, action: CenteredLabel)?
    private var hintIsPinned = false
    private var notice: Notice?
    private var noticeTimer: Task<Void, Never>?
    private var labelEdit: (id: ItemID, row: HistoryRow, field: NSTextField)?
    private var savingLabelID: ItemID?
    private var changingHistory = false
    private var draggingPin = false
    private var suppressDragClick = false
    private var lastPointerScreenLocation: NSPoint?
    private var selectingWithPointer = false
    private var layoutTrust: Bool?
    private var resultsDirty = true
    private var reloadingRows = false
    private var lastQuery: String?
    private var lastFilter: TypeFilter?
    private var allIDs = Set<ItemID>()
    private var fileCounts: [ItemID: Int] = [:]
    private var fileSizes: [ItemID: Int64] = [:]
    private var renderedID: ItemID?
    private var renderedSize = NSSize.zero
    private var opening = false
    private var presentationID = 0
    private var segments: NSSegmentedControl!
    private var filter: TypeFilter = .all
    private var rows: [IndexEntry?] = []
    private var items: [IndexEntry] = []
    private var initialRow: Int?
    private var selectedID: ItemID? {
        didSet { if oldValue != selectedID { clearNotice() } }
    }
    private var cache: [ItemID: [Representation]] = [:]
    private var cacheOrder: [ItemID] = []
    private var previewLoad: Task<Void, Never>?
    private var pasteRequest: UUID?
    private var icons: [String: NSImage] = [:]
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "panel")
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: HistoryModel, forceUntrusted: Bool = false, checkNow: @escaping () -> Void) {
        self.model = model; self.checkNow = checkNow; self.forceUntrusted = forceUntrusted
        super.init(contentRect: NSRect(x: 0, y: 0, width: 720, height: 460),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = String(localized: "Clipnoir", comment: "Panel window title")
        level = .floating; hidesOnDeactivate = false; isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        isOpaque = false; backgroundColor = .clear; hasShadow = true; sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let glass = NSGlassEffectView()
        glass.cornerRadius = 16
        glass.contentView = root
        contentView = glass
        root.frame = NSRect(x: 0, y: 0, width: 720, height: 460)
        root.autoresizingMask = [.width, .height]
        search.placeholderString = String(localized: "Search", comment: "History search placeholder")
        search.setAccessibilityLabel(String(localized: "Search history", comment: "Search accessibility label"))
        search.delegate = self; search.sendsSearchStringImmediately = true
        search.drawsBackground = true
        search.backgroundColor = .textBackgroundColor
        search.wantsLayer = true
        search.layer?.cornerRadius = 10
        search.layer?.borderWidth = 1
        search.layer?.borderColor = NSColor.separatorColor.cgColor
        root.addSubview(search)
        segments = NSSegmentedControl(labels: [
            String(localized: "All", comment: "All items filter"), String(localized: "Text", comment: "Text filter"),
            String(localized: "Images", comment: "Images filter"), String(localized: "Files", comment: "Files filter"),
            String(localized: "Secrets", comment: "Secrets filter")], trackingMode: .selectOne, target: self, action: #selector(filterChanged))
        segments.font = .systemFont(ofSize: 11)
        segments.segmentStyle = .rounded
        segments.selectedSegmentBezelColor = .controlBackgroundColor
        segments.selectedSegment = 0
        for i in 0..<5 { segments.setWidth(57.6, forSegment: i) }
        root.addSubview(segments)
        table.addTableColumn(NSTableColumn(identifier: .init("content")))
        table.headerView = nil; table.rowHeight = 32; table.intercellSpacing = .zero
        table.style = .plain; table.backgroundColor = .clear
        table.floatsGroupRows = false
        table.gridStyleMask = []
        table.columnAutoresizingStyle = .lastColumnOnlyAutoresizingStyle
        table.tableColumns.first?.minWidth = 0
        table.selectionHighlightStyle = .regular
        table.allowsEmptySelection = false
        table.dataSource = self; table.delegate = self
        table.target = self; table.action = #selector(clicked)
        table.registerForDraggedTypes([Self.pinDragType])
        table.setDraggingSourceOperationMask(.move, forLocal: true)
        table.setDraggingSourceOperationMask([], forLocal: false)
        table.setAccessibilityLabel(String(localized: "Clipboard history", comment: "History table accessibility label"))
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.drawsBackground = false
        root.addSubview(scroll)
        header.font = .systemFont(ofSize: 11); header.textColor = .secondaryLabelColor
        header.lineBreakMode = .byTruncatingTail
        root.addSubview(header); root.addSubview(preview)
        empty.alignment = .center; empty.textColor = .secondaryLabelColor
        root.addSubview(empty)
        let message = CenteredLabel(labelWithString: String(localized: "Grant Accessibility to paste automatically", comment: "Copy-only permission banner"))
        message.font = .systemFont(ofSize: 11); message.frame = NSRect(x: 12, y: 4, width: 480, height: 24)
        banner.addSubview(message)
        let settings = NSButton(title: String(localized: "Open Settings", comment: "Open Accessibility settings button"), target: self, action: #selector(openSettings))
        settings.bezelStyle = .rounded; settings.controlSize = .small
        settings.frame = NSRect(x: 588, y: 4, width: 120, height: 24); banner.addSubview(settings)
        let bannerLine = NSBox(frame: NSRect(x: 0, y: 0, width: 720, height: 1))
        bannerLine.boxType = .custom; bannerLine.borderWidth = 0
        bannerLine.contentViewMargins = .zero
        bannerLine.fillColor = .separatorColor
        banner.addSubview(bannerLine)
        root.addSubview(banner)
        for (key, actionLabel) in [
            ("↩", primaryHint),
            ("⌘↩", CenteredLabel(labelWithString: String(localized: "Copy", comment: "Copy key hint"))),
            ("⇧↩", CenteredLabel(labelWithString: String(localized: "Plain text", comment: "Plain text key hint"))),
            ("⌥P", pinHint)
        ] {
            let keyLabel = CenteredLabel(labelWithString: key)
            keyLabel.font = .systemFont(ofSize: 11, weight: .semibold); keyLabel.textColor = .labelColor
            actionLabel.font = .systemFont(ofSize: 11); actionLabel.textColor = .secondaryLabelColor
            footer.addSubview(keyLabel)
            footer.addSubview(actionLabel)
            let hint = (key: keyLabel, action: actionLabel)
            footerHints.append(hint)
            if key == "⌘↩" { copyHint = hint }
        }
        root.addSubview(footer)
        footerNotice.font = .systemFont(ofSize: 11)
        footerNotice.textColor = .labelColor
        footerNotice.lineBreakMode = .byTruncatingTail
        footerNotice.frame = NSRect(x: 16, y: 0, width: 688, height: 32)
        footerNotice.isHidden = true
        root.addSubview(footerNotice)
        columnLine.boxType = .separator; headerLine.boxType = .separator
        root.addSubview(columnLine); root.addSubview(headerLine)
        let footerLine = NSBox(frame: NSRect(x: 0, y: 32, width: 720, height: 1))
        footerLine.boxType = .separator; root.addSubview(footerLine)
        model.onChange = { [weak self] in
            guard let self else { return }
            self.resultsDirty = true
            guard !self.opening, self.labelEdit == nil, !self.draggingPin else { return }
            self.reload(preserve: true)
            if !self.isVisible { self.prepareOffscreen() }
        }
        layoutPanel(); reload(preserve: false)
    }

    private func layoutPanel() {
        let trust = trusted
        guard layoutTrust != trust else { return }
        layoutTrust = trust
        banner.isHidden = trust
        primaryHint.stringValue = trust ? String(localized: "Paste", comment: "Paste key hint") : String(localized: "Copy", comment: "Copy-only Return hint")
        copyHint?.key.isHidden = !trust
        copyHint?.action.isHidden = !trust
        layoutFooterHints()
        banner.frame = NSRect(x: 0, y: 428, width: 720, height: 32)
        let top: CGFloat = banner.isHidden ? 460 : 428
        columnLine.frame = NSRect(x: 304, y: 32, width: 1, height: top - 32)
        headerLine.frame = NSRect(x: 305, y: top - 40, width: 415, height: 1)
        search.frame = NSRect(x: 8, y: top - 40, width: 288, height: 32)
        segments.frame = NSRect(x: 8, y: top - 72, width: 288, height: 24)
        scroll.frame = NSRect(x: 8, y: 40, width: 288, height: top - 120)
        table.tableColumns.first?.width = scroll.contentSize.width
        header.frame = NSRect(x: 320, y: top - 32, width: 384, height: 24)
        preview.frame = NSRect(x: 329, y: 56, width: 367, height: top - 120)
        let emptyHeight = max(24, empty.frame.height)
        empty.frame = NSRect(x: 36, y: scroll.frame.midY - emptyHeight / 2, width: 232, height: emptyHeight)
    }
    private func layoutFooterHints() {
        var x: CGFloat = 0
        for hint in footerHints where !hint.key.isHidden {
            let keyWidth = ceil(hint.key.intrinsicContentSize.width)
            let actionWidth = ceil(hint.action.intrinsicContentSize.width)
            hint.key.frame = NSRect(x: x, y: 0, width: keyWidth, height: 32)
            x += keyWidth + 4
            hint.action.frame = NSRect(x: x, y: 0, width: actionWidth, height: 32)
            x += actionWidth + 16
        }
    }
    func prepareOffscreen() { contentView?.layoutSubtreeIfNeeded(); displayIfNeeded() }
    func present() -> Int {
        let start = CACurrentMediaTime()
        presentationID &+= 1
        opening = true
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        sharingType = (UserDefaults.standard.object(forKey: "hideFromCapture") as? Bool ?? true) ? .none : .readOnly
        if !search.stringValue.isEmpty { search.stringValue = "" }
        if filter != .all { filter = .all; segments.selectedSegment = 0 }
        layoutPanel()
        let layoutEnd = CACurrentMediaTime()
        reload(preserve: false)
        let resultsEnd = CACurrentMediaTime()
        let cursor = NSEvent.mouseLocation
        lastPointerScreenLocation = cursor
        if let visible = (NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main)?.visibleFrame {
            let origin = NSPoint(x: max(visible.minX, min(cursor.x, visible.maxX - 720)),
                                 y: max(visible.minY, min(cursor.y - 460, visible.maxY - 460)))
            if frame.origin != origin { setFrameOrigin(origin) }
        }
        let placementEnd = CACurrentMediaTime()
        makeKeyAndOrderFront(nil)
        if firstResponder !== search.currentEditor() { makeFirstResponder(search) }
        let ordered = CACurrentMediaTime()
        logger.info("panel_layout_ms=\((layoutEnd - start) * 1000, privacy: .public) panel_results_ms=\((resultsEnd - layoutEnd) * 1000, privacy: .public) panel_placement_ms=\((placementEnd - resultsEnd) * 1000, privacy: .public) panel_order_ms=\((ordered - placementEnd) * 1000, privacy: .public)")
        return presentationID
    }
    func finishPresenting(_ id: Int) {
        guard opening, presentationID == id else { return }
        opening = false
        guard isVisible else { return }
        // AppDelegate waits for visibility before refreshing the clipboard or mutating the preview tree.
        let start = CACurrentMediaTime()
        checkNow()
        let checked = CACurrentMediaTime()
        if resultsDirty, labelEdit == nil, !draggingPin { reload(preserve: true) }
        else { updatePreview() }
        let updated = CACurrentMediaTime()
        refreshVisibleTimes()
        let finished = CACurrentMediaTime()
        logger.info("panel_deferred_ms=\((finished - start) * 1000, privacy: .public) panel_clipboard_ms=\((checked - start) * 1000, privacy: .public) panel_preview_update_ms=\((updated - checked) * 1000, privacy: .public) panel_visible_times_ms=\((finished - updated) * 1000, privacy: .public)")
    }
    private func refreshVisibleTimes() {
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound, visible.length > 0 else { return }
        for row in visible.location..<min(rows.count, NSMaxRange(visible)) {
            guard let entry = rows[row], let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HistoryRow else { continue }
            let value = relative(entry.lastUsedAt)
            if cell.timeLabel.stringValue != value { cell.timeLabel.stringValue = value }
        }
    }
    override func resignKey() { super.resignKey(); orderOut(nil) }
    override func orderOut(_ sender: Any?) {
        opening = false
        pasteRequest = nil
        clearNotice()
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        cancelPreviewLoad()
        super.orderOut(sender)
    }
    @objc private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    @objc private func filterChanged() {
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        filter = TypeFilter(rawValue: segments.selectedSegment) ?? .all
        reload(preserve: false); makeFirstResponder(search)
    }
    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSSearchField === search { reload(preserve: false) }
    }
    private func reload(preserve: Bool) {
        if !preserve { pasteRequest = nil }
        let old = preserve ? selectedID : nil
        let position = scroll.contentView.bounds.origin
        let changed = resultsDirty || lastQuery != search.stringValue || lastFilter != filter
        if !changed {
            if !preserve, let first = initialRow {
                if table.selectedRow != first { table.selectRowIndexes(IndexSet(integer: first), byExtendingSelection: false) }
                scrollList(to: .zero)
            }
            if !opening { updatePreview() }
            return
        }
        if resultsDirty { allIDs = Set(model.index.results().orderedItems.map(\.id)) }
        let oldPosition = old.flatMap { id in items.firstIndex { $0.id == id } }
        var results = model.state == .ready ? model.index.results(query: search.stringValue, filter: filter) : HistoryIndex().results()
        if let id = savingLabelID, id == old, allIDs.contains(id), !search.stringValue.isEmpty,
           !results.orderedItems.contains(where: { $0.id == id }) {
            // Renaming can remove the only match keeping this item in the results.
            search.stringValue = ""
            results = model.index.results(filter: filter)
        }
        resultsDirty = false; lastQuery = search.stringValue; lastFilter = filter
        items = results.orderedItems
        rows = results.pinned.isEmpty ? items.map(Optional.some) : [nil] + results.pinned.map(Optional.some) + [nil] + results.history.map(Optional.some)
        if filter == .all, search.stringValue.isEmpty, let historyRow = rows.firstIndex(where: { $0?.isPinned == false }) {
            initialRow = historyRow
        } else {
            initialRow = rows.firstIndex { $0 != nil }
        }
        let valid = allIDs
        cache = cache.filter { valid.contains($0.key) }
        cacheOrder.removeAll { !valid.contains($0) }
        fileCounts = fileCounts.filter { valid.contains($0.key) }
        fileSizes = fileSizes.filter { valid.contains($0.key) }
        let fallback = oldPosition.flatMap { position in
            items.isEmpty ? nil : items[min(position, items.count - 1)].id
        }
        let row = old.flatMap { id in rows.firstIndex { $0?.id == id } }
            ?? fallback.flatMap { id in rows.firstIndex { $0?.id == id } }
            ?? initialRow
        reloadingRows = true
        table.reloadData()
        if let row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        else { table.deselectAll(nil) }
        reloadingRows = false
        scrollList(to: preserve ? position : .zero)
        empty.isHidden = !items.isEmpty
        scroll.isHidden = items.isEmpty
        switch model.state {
        case .loading: empty.stringValue = ""
        case .failed: empty.stringValue = String(localized: "History can’t be opened.", comment: "History loading failure")
        case .ready:
            if allIDs.isEmpty {
                empty.stringValue = String(localized: "Start by copying something\nCopied text, images and files will appear here.\nOpen Clipnoir with ⌥⇧⌘V", comment: "Empty history and current development shortcut")
            } else {
                empty.stringValue = String(localized: "No results\nTry another word, or press Esc to clear search.", comment: "No matching history")
            }
        }
        if !empty.isHidden, model.state == .ready {
            let paragraph = NSMutableParagraphStyle()
            paragraph.alignment = .center; paragraph.minimumLineHeight = 24; paragraph.maximumLineHeight = 24
            let value = empty.stringValue
            let styled = NSMutableAttributedString(string: value, attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: paragraph])
            if let first = value.split(separator: "\n").first {
                let titleParagraph = NSMutableParagraphStyle()
                titleParagraph.alignment = .center; titleParagraph.minimumLineHeight = 28; titleParagraph.maximumLineHeight = 28
                styled.addAttributes([.font: NSFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: NSColor.labelColor, .paragraphStyle: titleParagraph], range: NSRange(location: 0, length: String(first).utf16.count))
            }
            empty.attributedStringValue = styled
            let height = ceil(styled.boundingRect(with: NSSize(width: 228, height: 400), options: [.usesLineFragmentOrigin, .usesFontLeading]).height) + 8
            empty.frame = NSRect(x: 36, y: scroll.frame.midY - height / 2, width: 232, height: height)
        }
        updatePreview()
    }
    private func scrollList(to position: NSPoint) {
        if scroll.contentView.bounds.origin != position {
            scroll.contentView.scroll(to: position)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat { rows[row] == nil ? 24 : 32 }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { rows[row] != nil }
    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { rows[row] == nil }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        guard let entry = rows[row] else {
            let label = CenteredLabel(labelWithString: row == 0 ? String(localized: "Pinned", comment: "Pinned section") : String(localized: "History", comment: "History section"))
            label.font = .systemFont(ofSize: 11, weight: .semibold); label.textColor = .secondaryLabelColor
            let view = NSView(frame: NSRect(x: 0, y: 0, width: tableView.bounds.width, height: 24))
            label.frame = view.bounds.insetBy(dx: 8, dy: 0)
            label.autoresizingMask = [.width, .height]
            view.addSubview(label)
            return view
        }
        let identifier = NSUserInterfaceItemIdentifier("history-item")
        let cell = (tableView.makeView(withIdentifier: identifier, owner: self) as? HistoryRow) ?? HistoryRow()
        cell.identifier = identifier
        cell.sourceIcon = appIcon(entry.sourceApp.bundleID)
        cell.setLabel(entry.label)
        cell.timeLabel.stringValue = relative(entry.lastUsedAt)
        cell.contentLabel.value = entry.kind == .image ? String(localized: "Image", comment: "Image row kind") + " " + entry.preview : entry.preview
        cell.contentLabel.query = search.stringValue
        cell.applySelection(tableView.isRowSelected(row))
        return cell
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        rows[row] == nil ? HistorySectionRow() : HistorySelectionRow()
    }
    func tableView(_ tableView: NSTableView, pasteboardWriterForRow row: Int) -> (any NSPasteboardWriting)? {
        guard labelEdit == nil, !changingHistory, let entry = rows[row], entry.isPinned else { return nil }
        let item = NSPasteboardItem()
        item.setString(entry.id.uuidString, forType: Self.pinDragType)
        return item
    }
    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession,
                   willBeginAt screenPoint: NSPoint, forRowIndexes rowIndexes: IndexSet) {
        draggingPin = true
        suppressDragClick = true
        clearNotice()
        if table.selectedRowIndexes != rowIndexes {
            table.selectRowIndexes(rowIndexes, byExtendingSelection: false)
        }
    }
    func tableView(_ tableView: NSTableView, draggingSession session: NSDraggingSession,
                   endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        lastPointerScreenLocation = NSEvent.mouseLocation
        draggingPin = false
        if resultsDirty { reload(preserve: true) }
    }
    func tableView(_ tableView: NSTableView, validateDrop info: any NSDraggingInfo, proposedRow row: Int,
                   proposedDropOperation operation: NSTableView.DropOperation) -> NSDragOperation {
        pinDrop(info, row: row, operation: operation) == nil ? [] : .move
    }
    func tableView(_ tableView: NSTableView, acceptDrop info: any NSDraggingInfo, row: Int,
                   dropOperation operation: NSTableView.DropOperation) -> Bool {
        guard let (id, index) = pinDrop(info, row: row, operation: operation) else { return false }
        changeHistory(for: id) { try await $0.movePin(id, to: index) }
        return true
    }
    private func pinDrop(_ info: any NSDraggingInfo, row: Int, operation: NSTableView.DropOperation) -> (ItemID, Int)? {
        guard draggingPin, !changingHistory, operation == .above, row > 0, row <= rows.count,
              info.draggingSource as? NSTableView === table,
              let rawID = info.draggingPasteboard.string(forType: Self.pinDragType),
              let id = ItemID(uuidString: rawID), let source = model.index.entry(for: id)?.pinOrder else { return nil }
        // Translate the visible insertion gap into the full pin order, including filtered-out pins.
        let destination: Int
        if row < rows.count, let next = rows[row], next.isPinned,
           let order = model.index.entry(for: next.id)?.pinOrder {
            destination = order - (source < order ? 1 : 0)
        } else if let previous = rows[row - 1], previous.isPinned,
                  let order = model.index.entry(for: previous.id)?.pinOrder {
            destination = order + (source > order ? 1 : 0)
        } else {
            return nil
        }
        return destination == source ? nil : (id, destination)
    }
    private func appIcon(_ bundleID: String?) -> NSImage? {
        let key = bundleID ?? ""
        if let icon = icons[key] { return icon }
        let icon = bundleID.flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }.map { NSWorkspace.shared.icon(forFile: $0.path) }
            ?? NSImage(systemSymbolName: "app", accessibilityDescription: nil)
        icons[key] = icon
        return icon
    }
    func applyDevOptions(query: String?, selection: Int?) {
        if let query { search.stringValue = query; reload(preserve: false) }
        if let selection, items.indices.contains(selection),
           let row = rows.firstIndex(where: { $0?.id == items[selection].id }) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
    }
    private func formattedSize(_ bytes: Int64) -> String {
        switch PanelSizeUnit(byteCount: bytes) {
        case .bytes: String(localized: "\(bytes.formatted()) B", comment: "Short byte size below one kilobyte")
        case .formattedFileSize: ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        }
    }
    private func relative(_ date: Date) -> String {
        switch RelativeTime(date) {
        case .now: String(localized: "now", comment: "Less than one minute ago")
        case .minutes(let n): String(localized: "\(n) min", comment: "Minutes ago")
        case .hours(let n): String(localized: "\(n) h", comment: "Hours ago")
        case .days(let n): String(localized: "\(n) d", comment: "Days ago")
        case .date(let date): date.formatted(date: .abbreviated, time: .omitted)
        }
    }
    func tableViewSelectionDidChange(_ notification: Notification) {
        if !reloadingRows { updatePreview() }
    }
    private func followPointer() {
        let screenPoint = NSEvent.mouseLocation
        guard screenPoint != lastPointerScreenLocation else { return }
        lastPointerScreenLocation = screenPoint
        guard isKeyWindow, !reloadingRows, !scroll.isHidden, labelEdit == nil, pasteRequest == nil,
              !draggingPin, NSEvent.pressedMouseButtons == 0 else { return }
        let point = table.convert(convertPoint(fromScreen: screenPoint), from: nil)
        guard table.visibleRect.contains(point) else { return }
        let row = table.row(at: point)
        guard rows.indices.contains(row), rows[row] != nil, row != table.selectedRow else { return }
        selectingWithPointer = true
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        selectingWithPointer = false
    }
    private var selected: IndexEntry? { rows.indices.contains(table.selectedRow) ? rows[table.selectedRow] : nil }
    private func cancelPreviewLoad() {
        previewLoad?.cancel()
        previewLoad = nil
    }
    private func updatePreview() {
        let entry = selected
        if selectedID != entry?.id {
            pasteRequest = nil
            cancelPreviewLoad()
        }
        let pinned = entry?.isPinned == true
        if hintIsPinned != pinned {
            hintIsPinned = pinned
            pinHint.stringValue = pinned ? String(localized: "Unpin", comment: "Unpin key hint")
                : String(localized: "Pin", comment: "Pin key hint")
            layoutFooterHints()
        }
        guard let entry else {
            header.stringValue = ""; selectedID = nil; renderedID = nil
            preview.subviews.forEach { $0.removeFromSuperview() }
            return
        }
        selectedID = entry.id
        updateHeader(entry)
        if renderedID != entry.id {
            preview.subviews.forEach { $0.removeFromSuperview() }; renderedID = nil
        }
        guard !opening, isVisible else { return }
        if renderedID == entry.id, renderedSize == preview.bounds.size { return }
        preview.subviews.forEach { $0.removeFromSuperview() }; renderedID = nil
        if let content = cache[entry.id] { render(entry, content); return }
        guard previewLoad == nil, pasteRequest == nil else { return }
        let delayForPointer = selectingWithPointer
        let id = entry.id
        previewLoad = Task { [weak self, model] in
            do {
                // Give a pointer sweep time to settle before starting an uncached read.
                if delayForPointer { try await Task.sleep(for: .milliseconds(40)) }
                try Task.checkCancellation()
                let content = try await model.content(of: id)
                guard !Task.isCancelled, let self else { return }
                self.previewLoad = nil
                guard self.selectedID == id, model.index.entry(for: id) != nil else { return }
                self.cache[id] = content; self.cacheOrder.append(id)
                while self.cacheOrder.count > 3 { self.cache.removeValue(forKey: self.cacheOrder.removeFirst()) }
                self.updatePreview()
            } catch {
                guard !Task.isCancelled else { return }
                self?.previewLoad = nil
                self?.logger.error("content error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
            }
        }
    }
    private func updateHeader(_ entry: IndexEntry) {
        var parts = [entry.sourceApp.name ?? String(localized: "Unknown app", comment: "Missing source app name"), relative(entry.lastUsedAt)]
        if entry.kind == .file {
            if let count = fileCounts[entry.id], count > 1 {
                parts.append(String(localized: "\(count) files", comment: "File count in preview header"))
            } else if let size = fileSizes[entry.id] { parts.append(formattedSize(size)) }
        } else { parts.append(formattedSize(Int64(entry.byteSize))) }
        header.stringValue = parts.joined(separator: " · ")
    }
    private func render(_ entry: IndexEntry, _ content: [Representation]) {
        renderedID = entry.id; renderedSize = preview.bounds.size
        switch entry.kind {
        case .text:
            let text = content.first { $0.type == CapturePolicy.plainType }.flatMap { String(data: $0.data, encoding: .utf8) } ?? ""
            let view = NSTextView(frame: preview.bounds)
            view.isEditable = false; view.drawsBackground = false; view.textContainerInset = .zero
            view.textContainer?.lineFragmentPadding = 0
            view.font = .systemFont(ofSize: 13); view.textColor = .labelColor
            let paragraph = NSMutableParagraphStyle(); paragraph.minimumLineHeight = 28; paragraph.maximumLineHeight = 28
            view.defaultParagraphStyle = paragraph; view.string = String(text.prefix(100_000))
            let scroller = NSScrollView(frame: preview.bounds); scroller.drawsBackground = false; scroller.hasVerticalScroller = true; scroller.autohidesScrollers = true
            scroller.documentView = view; view.isVerticallyResizable = true
            view.textContainer?.widthTracksTextView = true
            preview.addSubview(scroller)
        case .image:
            let view = NSImageView(frame: preview.bounds.insetBy(dx: 0, dy: 28))
            view.imageScaling = .scaleProportionallyUpOrDown
            view.image = content.first { $0.type == "public.png" }.flatMap { NSImage(data: $0.data) }
            preview.addSubview(view)
            let caption = NSTextField(labelWithString: entry.preview); caption.textColor = .secondaryLabelColor
            caption.alignment = .center; caption.frame = NSRect(x: 0, y: 0, width: preview.bounds.width, height: 24)
            preview.addSubview(caption)
        case .file:
            guard let rep = content.first(where: { $0.type == CapturePolicy.fileType }), let urls = try? PastePlan.fileURLs(rep.data) else { return }
            fileCounts[entry.id] = urls.count
            let size = urls.count == 1 ? urls.first.flatMap { FilePreview.fileSize($0) } : nil
            fileSizes[entry.id] = size
            updateHeader(entry)
            preview.addSubview(FilePreview.make(urls: urls, bounds: preview.bounds, singleFileSize: size, sizeString: formattedSize))
        }
    }
    @objc private func clicked() {
        guard !suppressDragClick, labelEdit == nil,
              rows.indices.contains(table.clickedRow), rows[table.clickedRow] != nil else { return }
        let flags: NSEvent.ModifierFlags = NSApp.currentEvent?.modifierFlags.contains(.command) == true ? [.command] : []
        useSelected(flags: flags, start: CACurrentMediaTime())
    }
    private func useSelected(flags: NSEvent.ModifierFlags, start: CFTimeInterval) {
        guard !changingHistory, pasteRequest == nil, let entry = selected else { return }
        guard let content = cache[entry.id] else {
            // Paste immediately requests the selected item if its preview is still loading.
            cancelPreviewLoad()
            let request = UUID(); pasteRequest = request
            Task { [weak self, model] in
                do {
                    let content = try await model.content(of: entry.id)
                    guard let self, self.isVisible, self.pasteRequest == request, self.selectedID == entry.id else { return }
                    self.pasteRequest = nil
                    self.finishPaste(entry: entry, content: content, flags: flags, start: start)
                } catch {
                    guard let self, self.isVisible, self.pasteRequest == request else { return }
                    self.pasteRequest = nil
                    NSSound.beep()
                    self.logger.error("paste error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
                }
            }
            return
        }
        finishPaste(entry: entry, content: content, flags: flags, start: start)
    }
    private func finishPaste(entry: IndexEntry, content: [Representation], flags: NSEvent.ModifierFlags, start: CFTimeInterval) {
        do {
            let plan = try PastePlan(kind: entry.kind, representations: content, mode: flags.contains(.shift) ? .plainText : .normal)
            guard PasteEngine.write(plan) else { NSSound.beep(); logger.error("paste error=writeFailed"); return }
            orderOut(nil)
            if !flags.contains(.command), trusted { _ = PasteEngine.post(start: start) }
            Task { await model.markUsed(entry.id) }
        } catch { NSSound.beep(); logger.error("paste error=invalidPlan") }
    }
    private func showNotice(_ notice: Notice) {
        noticeTimer?.cancel()
        self.notice = notice
        let message = notice.message
        footerNotice.stringValue = message
        footer.isHidden = true
        footerNotice.isHidden = false
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
        noticeTimer = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { self?.clearNotice() }
        }
    }
    private func clearNotice() {
        guard notice != nil else { return }
        noticeTimer?.cancel()
        noticeTimer = nil
        notice = nil
        footerNotice.isHidden = true
        footer.isHidden = false
    }
    private func changeHistory(for id: ItemID, _ change: @escaping (HistoryModel) async throws -> Void) {
        guard !changingHistory else { return }
        changingHistory = true
        pasteRequest = nil
        Task { [weak self, model] in
            defer {
                self?.changingHistory = false
                self?.savingLabelID = nil
            }
            do {
                try await change(model)
                if let self, self.isKeyWindow, self.table.selectedRow >= 0 {
                    self.table.scrollRowToVisible(self.table.selectedRow)
                }
            } catch {
                guard let self, self.isKeyWindow else { return }
                NSSound.beep()
                if error as? HistoryStoreError == .pinLimit, self.selectedID == id {
                    self.showNotice(.pinLimit)
                }
            }
        }
    }
    private func deleteSelected() {
        guard !changingHistory, let entry = selected else { return }
        if entry.isPinned {
            if case .confirmDelete(entry.id, let deadline) = notice, CACurrentMediaTime() < deadline {
                clearNotice()
            } else {
                showNotice(.confirmDelete(entry.id, deadline: CACurrentMediaTime() + 2))
                return
            }
        }
        changeHistory(for: entry.id) { try await $0.delete(entry.id) }
    }
    private func moveSelectedPin(by offset: Int) {
        let row = table.selectedRow + offset
        guard let entry = selected, entry.isPinned, rows.indices.contains(row), let neighbor = rows[row],
              let order = neighbor.pinOrder else { NSSound.beep(); return }
        changeHistory(for: entry.id) { try await $0.movePin(entry.id, to: order) }
    }
    private func beginLabelEdit() {
        guard !changingHistory, let entry = selected else { return }
        table.scrollRowToVisible(table.selectedRow)
        guard let row = table.view(atColumn: 0, row: table.selectedRow, makeIfNecessary: true) as? HistoryRow else { return }
        let field = HistoryLabelEditor(string: entry.label ?? "")
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        field.font = font
        field.usesSingleLineMode = true
        field.allowsWritingTools = false
        field.isAutomaticTextCompletionEnabled = false
        field.cell?.isScrollable = true
        let placeholder = String(localized: "Label", comment: "Inline history label placeholder")
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: NSColor.placeholderTextColor, .font: font
        ])
        field.setAccessibilityLabel(placeholder)
        field.delegate = self
        pasteRequest = nil
        labelEdit = (entry.id, row, field)
        row.showEditor(field)
        field.selectText(nil)
        if let editor = field.currentEditor() {
            editor.selectedRange = NSRange(location: 0, length: (editor.string as NSString).length)
        } else {
            endLabelEdit(focusSearch: true)
        }
    }
    private func endLabelEdit(focusSearch: Bool) {
        guard let edit = labelEdit else { return }
        lastPointerScreenLocation = NSEvent.mouseLocation
        labelEdit = nil
        edit.field.abortEditing()
        edit.row.hideEditor(edit.field)
        if focusSearch { makeFirstResponder(search) }
        if resultsDirty { reload(preserve: true) }
    }
    func controlTextDidEndEditing(_ notification: Notification) {
        if let edit = labelEdit, notification.object as? NSTextField === edit.field {
            endLabelEdit(focusSearch: false)
        }
    }
    private func labelEditorHandles(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, let edit = labelEdit else { return false }
        switch Int(event.keyCode) {
        case kVK_Escape:
            endLabelEdit(focusSearch: true)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            guard let editor = edit.field.currentEditor() as? NSTextView, !editor.hasMarkedText() else { return false }
            let label = editor.string
            endLabelEdit(focusSearch: true)
            savingLabelID = edit.id
            changeHistory(for: edit.id) { try await $0.setLabel(edit.id, label: label) }
        default: return false
        }
        return true
    }
    override func sendEvent(_ event: NSEvent) {
        if event.type == .mouseMoved { followPointer() }
        if event.type == .scrollWheel { lastPointerScreenLocation = NSEvent.mouseLocation }
        if labelEdit != nil {
            if !labelEditorHandles(event) { super.sendEvent(event) }
            return
        }
        if event.type == .leftMouseDown { suppressDragClick = false }
        if event.type == .keyDown {
            let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
            let key = Int(event.keyCode)
            if flags == .option, key == kVK_Delete {
                if !event.isARepeat { deleteSelected() }
                return
            }
            clearNotice()
            switch (flags, key) {
            case (.option, kVK_ANSI_P):
                if !event.isARepeat, let id = selected?.id {
                    changeHistory(for: id) { try await $0.togglePin(id) }
                }
                return
            case (.option, kVK_ANSI_R):
                if !event.isARepeat { beginLabelEdit() }
                return
            case ([.option, .command], kVK_UpArrow):
                moveSelectedPin(by: -1); return
            case ([.option, .command], kVK_DownArrow):
                moveSelectedPin(by: 1); return
            default: break
            }
            if flags == .command, let n = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].firstIndex(of: key) {
                if items.indices.contains(n), let row = rows.firstIndex(where: { $0?.id == items[n].id }) {
                    table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    useSelected(flags: [], start: CACurrentMediaTime())
                }
                return
            }
            if !flags.contains(.option), !flags.contains(.control) {
                switch key {
                case kVK_UpArrow where flags.isEmpty, kVK_DownArrow where flags.isEmpty:
                    lastPointerScreenLocation = NSEvent.mouseLocation
                    let selectable = rows.indices.filter { rows[$0] != nil }
                    if !selectable.isEmpty {
                        let current = selectable.firstIndex(of: table.selectedRow) ?? 0
                        let next = max(0, min(selectable.count - 1, current + (key == kVK_UpArrow ? -1 : 1)))
                        table.selectRowIndexes(IndexSet(integer: selectable[next]), byExtendingSelection: false)
                        table.scrollRowToVisible(selectable[next])
                    }
                    return
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    useSelected(flags: flags, start: CACurrentMediaTime()); return
                case kVK_Tab where !flags.contains(.command):
                    filter = flags.contains(.shift) ? filter.previous : filter.next
                    segments.selectedSegment = filter.rawValue; reload(preserve: false); return
                case kVK_Escape where flags.isEmpty:
                    if search.stringValue.isEmpty { orderOut(nil) }
                    else { search.stringValue = ""; reload(preserve: false) }
                    return
                default: break
                }
            }
        }
        if event.type == .keyDown, !event.modifierFlags.contains(.command),
           !event.modifierFlags.contains(.control),
           let characters = event.characters, characters.unicodeScalars.contains(where: { $0.value >= 0x20 && $0.value < 0xF700 }),
           firstResponder !== search.currentEditor() {
            makeFirstResponder(search)
        }
        super.sendEvent(event)
    }
}
