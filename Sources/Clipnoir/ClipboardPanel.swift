import AppKit
import Carbon
import ClipnoirCore
import LocalAuthentication
import OSLog
import QuartzCore

struct PanelPresentation {
    let id: Int
    let startedAt: CFTimeInterval
    let layoutMS: Double
    let resultsMS: Double
    let placementMS: Double
    let orderedAt: CFTimeInterval
    let shownAt: CFTimeInterval
    let orderMS: Double
    let fullReloads: Int
    let heightQueries: Int
    let rowViews: Int
    var focusMS: Double { (shownAt - orderedAt) * 1_000 }
}

@MainActor
final class ClipboardPanel: NSPanel, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    private enum Notice {
        case pinLimit
        case confirmDelete(ItemID, deadline: CFTimeInterval)
        case previewFailed, revealFailed, pasteFailed, changeFailed

        var message: String {
            switch self {
            case .pinLimit:
                L10n.text("Can’t pin: pinned items would exceed 1 GB.", comment: "Footer notice for the pinned history size limit")
            case .confirmDelete:
                L10n.text("Press ⌥⌫ again to delete this pinned item.", comment: "Footer notice before deleting a pinned history item")
            case .previewFailed:
                L10n.text("Couldn’t load the preview.", comment: "History preview failure notice")
            case .revealFailed:
                L10n.text("Couldn’t reveal this item.", comment: "History reveal failure notice")
            case .pasteFailed:
                L10n.text("Couldn’t use this item.", comment: "History copy or paste failure notice")
            case .changeFailed:
                L10n.text("Couldn’t change this item.", comment: "History change failure notice")
            }
        }
    }
    private enum ItemAction: Int, CaseIterable {
        case paste, copy, plainText, pin, secret, rename, reveal, delete

        var shortcut: (keyCode: Int, equivalent: String, modifiers: NSEvent.ModifierFlags) {
            switch self {
            case .paste: (kVK_Return, "\r", [])
            case .copy: (kVK_Return, "\r", .command)
            case .plainText: (kVK_Return, "\r", .shift)
            case .pin: (kVK_ANSI_P, "p", .option)
            case .secret: (kVK_ANSI_S, "s", .option)
            case .rename: (kVK_ANSI_R, "r", .option)
            case .reveal: (kVK_ANSI_Y, "y", .command)
            case .delete: (kVK_Delete, "\u{08}", .option)
            }
        }

        init?(keyCode: Int, flags: NSEvent.ModifierFlags) {
            let key = keyCode == kVK_ANSI_KeypadEnter ? kVK_Return : keyCode
            guard let action = Self.allCases.first(where: {
                $0.shortcut.keyCode == key && $0.shortcut.modifiers == flags
            }) else { return nil }
            self = action
        }

        func title(pinned: Bool, secret: Bool, trusted: Bool) -> String {
            switch self {
            case .paste where trusted: L10n.text("Paste", comment: "Paste the selected item")
            case .paste, .copy: L10n.text("Copy", comment: "Copy the selected item")
            case .plainText: L10n.text("Paste as Plain Text", comment: "Paste the selected item as plain text")
            case .pin where pinned: L10n.text("Unpin", comment: "Unpin the selected item")
            case .pin: L10n.text("Pin", comment: "Pin the selected item")
            case .secret where secret: L10n.text("Unmark Secret", comment: "Remove secret protection from the selected item")
            case .secret: L10n.text("Mark Secret", comment: "Make the selected item a secret")
            case .rename: L10n.text("Rename…", comment: "Edit the selected item's label")
            case .reveal: L10n.text("Reveal", comment: "Reveal the masked item")
            case .delete: L10n.text("Delete", comment: "Delete the selected item")
            }
        }

        var isPaste: Bool { self == .paste || self == .copy || self == .plainText }
    }

    private static let pinDragType = NSPasteboard.PasteboardType("io.github.yoswiroon.clipnoir.pin-reorder")
    private static let cornerRadius: CGFloat = 16
    // Above other apps’ modal windows (8) and below Emoji & Symbols (26), menus (101), and the Touch ID prompt (1000).
    static let windowLevel: NSWindow.Level = .statusBar
    static let defaultSize = NSSize(width: 720, height: 600)
    private static let minimumSize = NSSize(width: 720, height: 460)
    private static let sizeKey = "clipboardPanelSize"
    private var preferredSize: NSSize {
        let size = NSSizeFromString(defaults.string(forKey: Self.sizeKey) ?? "")
        guard size.width.isFinite, size.height.isFinite,
              size.width >= Self.minimumSize.width, size.height >= Self.minimumSize.height else { return Self.defaultSize }
        return size
    }
    private var visibleScreenFrame: NSRect?
    private var resizeDrag: (edges: NSCursor.FrameResizePosition, pointer: NSPoint, frame: NSRect)?
    private var pasteTarget: pid_t?
    private weak var activeItemMenu: HistoryItemMenu?
    private var menuChoice: ItemAction?
    private let model: HistoryModel
    private let checkNow: () -> Void
    private let forceUntrusted: Bool
    private let revealWithoutAuth: Bool
    private let defaults: UserDefaults
    private let captureVisible: Bool
    private let showClipnoirSettings: () -> Void
    private var openShortcut: ShortcutBinding?
    private var shareShortcut: ShortcutBinding?
    private var shareMode: Bool
    private var thumbnailRefreshQueued = false
    private var trusted: Bool { !forceUntrusted && PasteEngine.trusted }
    private let search = NSSearchField()
    private let table = NSTableView()
    private let scroll = NSScrollView()
    private let header = CenteredLabel(labelWithString: "")
    private let visibilityLabel = CenteredLabel(labelWithString: "")
    private let previewRegion = NSView()
    private let preview = HistoryPreviewContent()
    private let empty = NSTextField(wrappingLabelWithString: "")
    private let banner = PanelBaseView()
    private let shareStrip = NSView()
    private let shareSummary = CenteredLabel(labelWithString: "")
    private let shareTurnOff = CenteredLabel(labelWithString: "")
    private let root = NSView()
    private let glass = NSGlassEffectView()
    private let solidSurface = PanelBaseView()
    private var shouldRefreshShadow = true
    private let columnLine = NSBox()
    private let headerLine = NSBox()
    private let footer = NSView()
    private let footerLine = NSBox()
    private let primaryHint = CenteredLabel(labelWithString: "")
    private let pinHint = CenteredLabel(labelWithString: L10n.text("Pin", comment: "Pin key hint"))
    private let secretHint = CenteredLabel(labelWithString: ItemAction.secret.title(pinned: false, secret: false, trusted: false))
    private let footerNotice = CenteredLabel(labelWithString: "")
    private var footerHints: [(key: CenteredLabel, action: CenteredLabel)] = []
    private var hintIsPinned = false
    private var hintIsSecret = false
    private var hintCanReveal = false
    private var notice: Notice?
    private var noticeTimer: Task<Void, Never>?
    private var labelEdit: (id: ItemID, row: HistoryRow, field: NSTextField)?
    private var savingLabelID: ItemID?
    private var togglingSecretID: ItemID?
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
    private var historyHeadingRow: Int?
    private var fileCounts: [ItemID: Int] = [:]
    private var fileSizes: [ItemID: Int64] = [:]
    private var renderedID: ItemID?
    private var renderedSize = NSSize.zero
    private var opening = false
    private var presentationID = 0
    private var fullReloads = 0
    private var heightQueries = 0
    private var rowViews = 0
    private var historyGeneration = 0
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
    private var pasteLoad: Task<Void, Never>?
    private var authContext: LAContext?
    private var revealLoad: Task<Void, Never>?
    private var revealTimer: Task<Void, Never>?
    private var revealed: (id: ItemID, rowSummary: String, deadline: ContinuousClock.Instant)?
    private weak var revealedRow: HistoryRow?
    private var frostedPreview: FrostView?
    private var visibilityHairline: RevealHairline?
    private var icons: [String: NSImage] = [:]
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "panel")
    var pasteBenchmark: (target: pid_t, finished: (PasteEngine.BenchmarkTiming) -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(model: HistoryModel, forceUntrusted: Bool = false, revealWithoutAuth: Bool = false,
         shareMode: Bool = false, openShortcut: ShortcutBinding? = nil,
         shareShortcut: ShortcutBinding? = ShortcutAction.shareMode.defaultBinding,
         defaults: UserDefaults = .standard, captureVisible: Bool = false,
         showSettings: @escaping () -> Void = {}, checkNow: @escaping () -> Void) {
        self.model = model; self.checkNow = checkNow; self.forceUntrusted = forceUntrusted
        self.revealWithoutAuth = revealWithoutAuth
        self.shareMode = shareMode; self.openShortcut = openShortcut
        self.shareShortcut = shareShortcut
        self.defaults = defaults; self.showClipnoirSettings = showSettings
        self.captureVisible = captureVisible
        super.init(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = L10n.text("Clipnoir", comment: "Panel window title")
        level = Self.windowLevel; hidesOnDeactivate = false; isReleasedWhenClosed = false
        acceptsMouseMovedEvents = true
        isOpaque = false; backgroundColor = .clear; hasShadow = true
        SettingsDefaults.applyCaptureProtection(defaults, to: self, captureVisible: captureVisible)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let surface = PanelResizeSurface(frame: NSRect(origin: .zero, size: Self.defaultSize))
        // Glass rounds its material. Clip its content as well, including the full-width
        // permission banner and share strip, so the window shadow sees rounded alpha.
        surface.wantsLayer = true
        surface.clipsToBounds = true
        surface.layer?.cornerRadius = Self.cornerRadius
        glass.cornerRadius = Self.cornerRadius
        for backdrop in [glass as NSView, solidSurface] {
            backdrop.frame = surface.bounds
            backdrop.autoresizingMask = [.width, .height]
            surface.addSubview(backdrop)
        }
        contentView = surface
        root.autoresizingMask = [.width, .height]
        updateDisplayAccessibility()
        search.placeholderString = L10n.text("Search", comment: "History search placeholder")
        search.setAccessibilityLabel(L10n.text("Search history", comment: "Search accessibility label"))
        search.delegate = self; search.sendsSearchStringImmediately = true
        search.drawsBackground = true
        search.backgroundColor = .textBackgroundColor
        search.wantsLayer = true
        search.layer?.cornerRadius = 10
        search.layer?.borderWidth = 1
        search.layer?.borderColor = NSColor.separatorColor.cgColor
        root.addSubview(search)
        segments = NSSegmentedControl(labels: [
            L10n.text("All", comment: "All items filter"), L10n.text("Text", comment: "Text filter"),
            L10n.text("Images", comment: "Images filter"), L10n.text("Files", comment: "Files filter"),
            L10n.text("Secrets", comment: "Secrets filter")], trackingMode: .selectOne, target: self, action: #selector(filterChanged))
        segments.font = .systemFont(ofSize: 11)
        segments.segmentStyle = .rounded
        segments.selectedSegmentBezelColor = .controlBackgroundColor
        segments.selectedSegment = 0
        for i in 0..<5 { segments.setWidth(57.6, forSegment: i) }
        root.addSubview(segments)
        table.addTableColumn(NSTableColumn(identifier: .init("content")))
        table.headerView = nil; table.rowHeight = 28; table.intercellSpacing = .zero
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
        table.setAccessibilityLabel(L10n.text("Clipboard history", comment: "History table accessibility label"))
        scroll.documentView = table; scroll.hasVerticalScroller = true; scroll.autohidesScrollers = true; scroll.drawsBackground = false
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(queueThumbnailRefresh(_:)),
            name: NSView.boundsDidChangeNotification, object: scroll.contentView)
        root.addSubview(scroll)
        header.font = .systemFont(ofSize: 11); header.textColor = .secondaryLabelColor
        header.lineBreakMode = .byTruncatingTail
        (header.cell as? CenteredLabelCell)?.spokenValue = { [weak self] in
            guard let self, isVisible, let id = selected?.id, let entry = model.index.entry(for: id) else { return nil }
            let time = L10n.current.accessibilityRelative(RelativeTime(entry.lastUsedAt))
            return headerParts(entry, time: time).joined(separator: ", ")
        }
        visibilityLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        visibilityLabel.alignment = .right; visibilityLabel.isHidden = true
        previewRegion.wantsLayer = true
        previewRegion.clipsToBounds = true
        preview.setAccessibilityRole(.staticText)
        preview.setAccessibilityLabel(L10n.text("Preview", comment: "History preview accessibility label"))
        preview.spokenValue = { [weak self] in self?.previewAccessibilityValue() }
        previewRegion.addSubview(preview)
        root.addSubview(header); root.addSubview(visibilityLabel); root.addSubview(previewRegion)
        empty.isSelectable = false
        empty.alignment = .center; empty.textColor = .secondaryLabelColor
        root.addSubview(empty)
        let message = CenteredLabel(labelWithString: L10n.text("Grant Accessibility to paste automatically", comment: "Copy-only permission banner"))
        message.font = .systemFont(ofSize: 11); message.frame = NSRect(x: 12, y: 4, width: 480, height: 24)
        banner.addSubview(message)
        let settings = NSButton(title: L10n.text("Open Settings", comment: "Open Accessibility settings button"), target: self, action: #selector(openSettings))
        settings.bezelStyle = .rounded; settings.controlSize = .small
        settings.frame = NSRect(x: Self.defaultSize.width - 132, y: 4, width: 120, height: 24)
        banner.frame.size.width = Self.defaultSize.width
        settings.autoresizingMask = [.minXMargin]
        banner.addSubview(settings)
        let bannerLine = NSBox(frame: NSRect(x: 0, y: 0, width: banner.bounds.width, height: 1))
        bannerLine.autoresizingMask = [.width]
        bannerLine.boxType = .custom; bannerLine.borderWidth = 0
        bannerLine.contentViewMargins = .zero
        bannerLine.fillColor = .separatorColor
        banner.addSubview(bannerLine)
        root.addSubview(banner)
        shareStrip.wantsLayer = true
        shareStrip.layer?.backgroundColor = NSColor.shareAmber.cgColor
        updateShareShortcutHint()
        shareTurnOff.alignment = .right
        for label in [shareSummary, shareTurnOff] {
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.textColor = ClipnoirPalette.neutral10.nsColor
            label.lineBreakMode = .byTruncatingTail
            shareStrip.addSubview(label)
        }
        root.addSubview(shareStrip)
        let keycaps = FooterKeycapsView(frame: footer.bounds)
        keycaps.autoresizingMask = [.width, .height]
        footer.addSubview(keycaps)
        for (key, actionLabel) in [
            ("↩", primaryHint),
            ("⌘↩", CenteredLabel(labelWithString: L10n.text("Copy", comment: "Copy key hint"))),
            ("⌘Y", CenteredLabel(labelWithString: L10n.text("Reveal", comment: "Reveal key hint"))),
            ("⇧↩", CenteredLabel(labelWithString: L10n.text("Plain Text", comment: "Plain text key hint"))),
            ("⌥P", pinHint),
            ("⌥S", secretHint)
        ] {
            let keyLabel = CenteredLabel(labelWithString: key)
            keyLabel.font = .systemFont(ofSize: 11, weight: .semibold); keyLabel.textColor = .labelColor
            actionLabel.font = .systemFont(ofSize: 11); actionLabel.textColor = .secondaryLabelColor
            (actionLabel.cell as? CenteredLabelCell)?.spokenValue = { [weak actionLabel] in
                actionLabel.map { L10n.current.accessibilityFooterHint($0.stringValue, key: key) }
            }
            keycaps.addSubview(keyLabel)
            footer.addSubview(actionLabel)
            footerHints.append((key: keyLabel, action: actionLabel))
        }
        root.addSubview(footer)
        footerNotice.font = .systemFont(ofSize: 11)
        footerNotice.textColor = .labelColor
        footerNotice.lineBreakMode = .byTruncatingTail
        footerNotice.isHidden = true
        root.addSubview(footerNotice)
        columnLine.boxType = .separator; headerLine.boxType = .separator
        root.addSubview(columnLine); root.addSubview(headerLine)
        footerLine.boxType = .separator; root.addSubview(footerLine)
        model.onChange = { [weak self] in
            self?.historyChanged()
        }
        model.thumbnails.setSharing(shareMode)
        model.thumbnails.onAvailabilityChange = { [weak self] id in
            guard let self, isVisible, !opening else { return }
            refreshVisibleThumbnails(for: id)
        }
        layoutPanel(); reload(preserve: false)
    }

    private func layoutPanel(force: Bool = false) {
        let trust = trusted
        let size = contentView?.bounds.size ?? root.bounds.size
        if root.frame.size != size { root.frame.size = size }
        let width = size.width
        guard force || layoutTrust != trust || footerLine.frame.width != width
            || shareStrip.frame.maxY != root.bounds.height else { return }
        layoutTrust = trust
        banner.isHidden = trust
        shareStrip.isHidden = !shareMode
        primaryHint.stringValue = trust ? L10n.text("Paste", comment: "Paste key hint") : L10n.text("Copy", comment: "Copy-only Return hint")
        footer.frame = NSRect(x: 16, y: 0, width: width - 32, height: 32)
        footerNotice.frame = footer.frame
        footerLine.frame = NSRect(x: 0, y: 32, width: width, height: 1)
        layoutFooterHints()
        let stripTop = root.bounds.maxY
        shareStrip.frame = NSRect(x: 0, y: stripTop - 28, width: width, height: 28)
        shareTurnOff.frame = NSRect(x: width - 176, y: 0, width: 160, height: 28)
        shareSummary.frame = NSRect(x: 16, y: 0, width: width - 208, height: 28)
        let bannerTop = shareMode ? shareStrip.frame.minY : stripTop
        banner.frame = NSRect(x: 0, y: bannerTop - 32, width: width, height: 32)
        let top = trust ? bannerTop : banner.frame.minY
        columnLine.frame = NSRect(x: 304, y: 32, width: 1, height: top - 32)
        headerLine.frame = NSRect(x: 305, y: top - 40, width: max(0, width - 305), height: 1)
        search.frame = NSRect(x: 8, y: top - 40, width: 288, height: 32)
        segments.frame = NSRect(x: 8, y: top - 72, width: 288, height: 24)
        scroll.frame = NSRect(x: 8, y: 40, width: 288, height: top - 120)
        table.tableColumns.first?.width = scroll.contentSize.width
        header.frame = NSRect(x: 320, y: top - 32, width: previewHeaderWidth, height: 24)
        visibilityLabel.frame = NSRect(x: width - 104, y: top - 32, width: 88, height: 24)
        let region = NSRect(x: 305, y: 33, width: max(0, width - 305), height: top - 74)
        previewRegion.frame = region
        // Measure padding from the divider coordinates, including their 1 pt thickness.
        let previewPadding: CGFloat = 16
        let previewLeft = columnLine.frame.minX + previewPadding
        let previewRight = width - previewPadding
        let previewBottom = footerLine.frame.minY + previewPadding
        let previewTop = headerLine.frame.minY - previewPadding
        preview.frame = NSRect(x: previewLeft - region.minX, y: previewBottom - region.minY,
                               width: max(0, previewRight - previewLeft), height: previewTop - previewBottom)
        let emptyHeight = max(24, empty.frame.height)
        empty.frame = NSRect(x: 36, y: scroll.frame.midY - emptyHeight / 2, width: 232, height: emptyHeight)
    }
    private func layoutFooterHints() {
        let height = footer.bounds.height
        func width(of label: CenteredLabel) -> CGFloat {
            let text = ceil(label.attributedStringValue.size().width)
            let probe = NSRect(x: 0, y: 0, width: text + 16, height: height)
            let drawingWidth = label.cell?.drawingRect(forBounds: probe).width ?? probe.width
            return ceil(max(label.cell?.cellSize.width ?? 0, text + max(0, probe.width - drawingWidth) + 1))
        }
        var x: CGFloat = 0
        var hasRoom = true
        for hint in footerHints {
            let eligible = switch hint.key.stringValue {
            case "⌘↩": layoutTrust == true
            case "⌘Y": hintCanReveal
            case "⇧↩": !hintCanReveal
            default: true
            }
            hint.key.isHidden = true
            hint.action.isHidden = true
            guard eligible, hasRoom else { continue }
            let keyWidth = width(of: hint.key)
            let actionWidth = width(of: hint.action)
            let actionX = x + keyWidth + 4
            let end = actionX + actionWidth
            hasRoom = end <= footer.bounds.width
            guard hasRoom else { continue }
            hint.key.frame = NSRect(x: x, y: 0, width: keyWidth, height: height)
            hint.action.frame = NSRect(x: actionX, y: 0, width: actionWidth, height: height)
            hint.key.isHidden = false
            hint.action.isHidden = false
            x = end + 16
        }
    }

    func setShareMode(_ enabled: Bool) {
        guard shareMode != enabled else { return }
        shareMode = enabled
        model.thumbnails.setSharing(enabled)
        clearHistoryCaches()
        layoutPanel(force: true)
        if labelEdit != nil { endLabelEdit(focusSearch: true) }
        resultsDirty = true
        reload(preserve: true, forceFullReload: true)
        AccessibilityAnnouncement.post(enabled
            ? L10n.text("Share mode on", comment: "VoiceOver announcement when share mode is enabled")
            : L10n.text("Share mode off", comment: "VoiceOver announcement when share mode is disabled"), in: self)
    }
    private func clearHistoryCaches() {
        cancelPaste()
        cancelPreviewLoad()
        cancelRevealLoad()
        refrost()
        clearRenderedPreview()
        cache.removeAll()
        cacheOrder.removeAll()
        fileCounts.removeAll()
        fileSizes.removeAll()
    }
    func setShortcuts(_ shortcuts: [ShortcutAction: ShortcutBinding]) {
        openShortcut = shortcuts[.openPanel]
        shareShortcut = shortcuts[.shareMode]
        updateShareShortcutHint()
        resultsDirty = true
        if isVisible, labelEdit == nil { reload(preserve: true) }
    }
    private func updateShareShortcutHint() {
        shareTurnOff.stringValue = shareShortcut.map { shortcut in
            L10n.text("\(shortcut.display) Turn off", comment: "Share mode toggle shortcut on the share strip")
        } ?? ""
        shareTurnOff.isHidden = shareTurnOff.stringValue.isEmpty
    }
    func updateDisplayAccessibility() {
        let accessibility = DisplayAccessibility.shared
        let usesSolidSurface = accessibility.reduceTransparency || accessibility.increaseContrast
        guard root.superview == nil || glass.isHidden != usesSolidSurface else { return }
        glass.isHidden = usesSolidSurface
        solidSurface.isHidden = !usesSolidSurface
        if usesSolidSurface {
            glass.contentView = nil
            solidSurface.addSubview(root)
            root.frame = solidSurface.bounds
        } else {
            glass.contentView = root
            root.frame = glass.bounds
        }
        shouldRefreshShadow = true
        if isVisible { refreshShadowAfterDrawing() }
    }

    private func refreshShadowAfterDrawing() {
        guard shouldRefreshShadow else { return }
        shouldRefreshShadow = false
        displayIfNeeded()
        invalidateShadow()
    }

    func prepareOffscreen() { contentView?.layoutSubtreeIfNeeded(); displayIfNeeded() }
    func installFrameProbe() -> PanelFrameProbe {
        let probe = PanelFrameProbe()
        root.addSubview(probe)
        return probe
    }
    func present() -> PanelPresentation {
        let start = CACurrentMediaTime()
        presentationID &+= 1
        opening = true
        fullReloads = 0
        heightQueries = 0
        rowViews = 0
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        SettingsDefaults.applyCaptureProtection(defaults, to: self, captureVisible: captureVisible)
        if !search.stringValue.isEmpty { search.stringValue = "" }
        if filter != .all { filter = .all; segments.selectedSegment = 0 }
        let placementStart = CACurrentMediaTime()
        let cursor = NSEvent.mouseLocation
        lastPointerScreenLocation = cursor
        pasteTarget = NSWorkspace.shared.frontmostApplication?.processIdentifier
        visibleScreenFrame = (NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main)?.visibleFrame
        if let visible = visibleScreenFrame {
            let preferred = preferredSize
            let size = NSSize(width: min(preferred.width, visible.width), height: min(preferred.height, visible.height))
            let anchor = SettingsDefaults.position(defaults) == .center
                ? NSPoint(x: (visible.midX - size.width / 2).rounded(), y: (visible.midY - size.height / 2).rounded())
                : NSPoint(x: cursor.x, y: cursor.y - size.height)
            let origin = NSPoint(x: max(visible.minX, min(anchor.x, visible.maxX - size.width)),
                                 y: max(visible.minY, min(anchor.y, visible.maxY - size.height)))
            let placement = NSRect(origin: origin, size: size)
            if frame.size != size {
                setFrame(placement, display: false, animate: false)
                shouldRefreshShadow = true
            }
            else if frame.origin != origin { setFrameOrigin(origin) }
        }
        let placementEnd = CACurrentMediaTime()
        layoutPanel()
        let layoutEnd = CACurrentMediaTime()
        reload(preserve: false)
        if model.thumbnails.hasCachedImages { refreshVisibleThumbnails(requestMissing: false) }
        let resultsEnd = CACurrentMediaTime()
        makeKeyAndOrderFront(nil)
        let ordered = CACurrentMediaTime()
        if firstResponder !== search.currentEditor() { makeFirstResponder(search) }
        let sample = PanelPresentation(id: presentationID, startedAt: start, layoutMS: (placementStart - start + layoutEnd - placementEnd) * 1_000,
                                  resultsMS: (resultsEnd - layoutEnd) * 1_000,
                                  placementMS: (placementEnd - placementStart) * 1_000, orderedAt: ordered,
                                  shownAt: CACurrentMediaTime(), orderMS: (ordered - resultsEnd) * 1_000,
                                  fullReloads: fullReloads, heightQueries: heightQueries, rowViews: rowViews)
        refreshShadowAfterDrawing()
        logger.info("panel_layout_ms=\(sample.layoutMS, privacy: .public) panel_results_ms=\(sample.resultsMS, privacy: .public) panel_placement_ms=\(sample.placementMS, privacy: .public) panel_order_ms=\(sample.orderMS, privacy: .public) panel_focus_ms=\(sample.focusMS, privacy: .public) panel_full_reloads=\(sample.fullReloads, privacy: .public) panel_height_queries=\(sample.heightQueries, privacy: .public) panel_row_views=\(sample.rowViews, privacy: .public)")
        return sample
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
        refreshVisibleThumbnails()
        let finished = CACurrentMediaTime()
        logger.info("panel_deferred_ms=\((finished - start) * 1000, privacy: .public) panel_clipboard_ms=\((checked - start) * 1000, privacy: .public) panel_preview_update_ms=\((updated - checked) * 1000, privacy: .public) panel_visible_times_ms=\((finished - updated) * 1000, privacy: .public)")
        if NSWorkspace.shared.isVoiceOverEnabled, firstResponder === search.currentEditor() {
            NSAccessibility.post(element: search, notification: .focusedUIElementChanged)
        }
        announceSelection()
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
    @objc private func queueThumbnailRefresh(_ notification: Notification? = nil) {
        guard !shareMode, isVisible, !opening, !thumbnailRefreshQueued else { return }
        thumbnailRefreshQueued = true
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            thumbnailRefreshQueued = false
            if isVisible, !opening { refreshVisibleThumbnails() }
        }
    }
    private func refreshVisibleThumbnails(for id: ItemID? = nil, requestMissing: Bool = true) {
        guard !shareMode, !scroll.isHidden else { return }
        let visible = table.rows(in: table.visibleRect)
        guard visible.location != NSNotFound, visible.length > 0 else { return }
        for row in visible.location..<min(rows.count, NSMaxRange(visible)) {
            guard let entry = rows[row], entry.kind == .image, !entry.isSecret, id == nil || id == entry.id,
                  let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HistoryRow,
                  cell.representedID == entry.id else { continue }
            let image = model.thumbnails.cached(entry.id)
            cell.updateThumbnail(image, for: entry.id)
            if image == nil, requestMissing, model.index.entry(for: entry.id)?.isSecret == false {
                model.thumbnails.request(entry.id)
            }
        }
    }
    override func resignKey() {
        super.resignKey()
        if authContext == nil, activeItemMenu == nil { orderOut(nil) }
    }
    func dismissAuthentication() -> Bool {
        guard authContext != nil else { return false }
        orderOut(nil)
        return true
    }
    override func close() {
        orderOut(nil)
        super.close()
    }
    override func orderOut(_ sender: Any?) {
        activeItemMenu?.cancelTracking()
        menuChoice = nil
        opening = false
        resizeDrag = nil
        cancelPaste()
        cancelRevealLoad()
        authContext?.invalidate()
        authContext = nil
        refrost()
        clearNotice()
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        cancelPreviewLoad()
        makeFirstResponder(nil)
        super.orderOut(sender)
    }
    @objc private func openSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
    }
    @objc private func filterChanged() {
        if labelEdit != nil { endLabelEdit(focusSearch: false) }
        let previous = filter
        filter = TypeFilter(rawValue: segments.selectedSegment) ?? .all
        reload(preserve: false); makeFirstResponder(search)
        if previous != filter, let name = segments.label(forSegment: filter.rawValue) {
            AccessibilityAnnouncement.post(L10n.current.accessibilityFilter(name, results: items.count), in: self)
        }
    }
    func controlTextDidChange(_ notification: Notification) {
        if notification.object as? NSSearchField === search { reload(preserve: false) }
    }
    private func reload(preserve: Bool, forceFullReload: Bool = false) {
        if !preserve { cancelPaste() }
        let old = preserve ? selectedID : nil
        let changed = forceFullReload || resultsDirty || lastQuery != search.stringValue || lastFilter != filter
        if !changed {
            if !preserve, let first = initialRow {
                if table.selectedRow != first { table.selectRowIndexes(IndexSet(integer: first), byExtendingSelection: false) }
                scrollList(showing: first, from: .zero)
            }
            if !opening || shareMode { updatePreview() }
            return
        }
        if resultsDirty, shareMode {
            shareSummary.stringValue = L10n.current.shareSummary(secretCount: model.index.secretCount)
        }
        let position = preserve ? scroll.contentView.bounds.origin : .zero
        let oldPosition = old.flatMap { id in items.firstIndex { $0.id == id } }
        var results = model.state == .ready ? model.index.results(query: search.stringValue, filter: filter, metadataOnly: shareMode) : HistoryIndex().results()
        if let id = togglingSecretID ?? savingLabelID, id == old, let current = model.index.entry(for: id),
           !results.orderedItems.contains(where: { $0.id == id }) {
            // An edit can remove the only match keeping the selected item in the results.
            if togglingSecretID == id, filter == .secrets, !current.isSecret {
                filter = .all
                segments.selectedSegment = filter.rawValue
                results = model.index.results(query: search.stringValue, filter: filter, metadataOnly: shareMode)
            }
            if !search.stringValue.isEmpty, !results.orderedItems.contains(where: { $0.id == id }) {
                search.stringValue = ""
                results = model.index.results(filter: filter)
            }
        }
        resultsDirty = false; lastQuery = search.stringValue; lastFilter = filter
        items = results.orderedItems
        let hasPinnedHeading = !results.pinned.isEmpty
        let heading = hasPinnedHeading && !results.history.isEmpty ? results.pinned.count + 1 : nil
        var nextRows = items.map(Optional.some)
        if hasPinnedHeading { nextRows.insert(nil, at: 0) }
        if let heading { nextRows.insert(nil, at: heading) }
        let hadPinnedHeading = !rows.isEmpty && rows[0] == nil
        let geometryChanged = rows.count != nextRows.count || hadPinnedHeading != hasPinnedHeading || historyHeadingRow != heading
        historyHeadingRow = heading
        rows = nextRows
        if filter == .all, search.stringValue.isEmpty, !results.history.isEmpty {
            initialRow = heading.map { $0 + 1 } ?? 0
        } else {
            initialRow = items.isEmpty ? nil : (hasPinnedHeading ? 1 : 0)
        }
        let fallback = oldPosition.flatMap { position in
            items.isEmpty ? nil : items[min(position, items.count - 1)].id
        }
        let row = old.flatMap { id in rows.firstIndex { $0?.id == id } }
            ?? fallback.flatMap { id in rows.firstIndex { $0?.id == id } }
            ?? initialRow
        reloadingRows = true
        if geometryChanged || forceFullReload {
            if opening { fullReloads += 1 }
            table.reloadData()
        } else if !rows.isEmpty {
            // Refresh realized cells without invalidating the table's row-height cache.
            table.reloadData(forRowIndexes: IndexSet(integersIn: rows.indices), columnIndexes: IndexSet(integer: 0))
        }
        if let row { table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false) }
        else { table.deselectAll(nil) }
        reloadingRows = false
        if let row, !preserve { scrollList(showing: row, from: position) }
        else { scrollList(to: position) }
        empty.isHidden = !items.isEmpty
        scroll.isHidden = items.isEmpty
        switch model.state {
        case .loading: empty.stringValue = ""
        case .failed: empty.stringValue = L10n.text("History can’t be opened.", comment: "History loading failure")
        case .ready:
            if model.index.count == 0 {
                var value = L10n.text("Start by copying something\nCopied text, images and files will appear here.", comment: "Empty history")
                if let openShortcut {
                    value += "\n" + L10n.text("Open Clipnoir with \(openShortcut.display)", comment: "Empty history keyboard shortcut hint")
                }
                empty.stringValue = value
            } else {
                empty.stringValue = L10n.text("No results\nTry another word, or press Esc to clear search.", comment: "No matching history")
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
    private func scrollList(showing row: Int, from position: NSPoint) {
        let rect = table.rect(ofRow: row)
        let height = scroll.contentView.bounds.height
        var y = min(rect.minY, max(position.y, rect.maxY - height))
        if y != position.y {
            let topRow = table.row(at: NSPoint(x: table.bounds.midX, y: y))
            if topRow >= 0, table.rect(ofRow: topRow).minY < y {
                y = table.rect(ofRow: min(topRow + 1, row)).minY
            }
        }
        scrollList(to: NSPoint(x: position.x, y: y))
    }
    private func scrollList(to position: NSPoint) {
        if scroll.contentView.bounds.origin != position {
            scroll.contentView.scroll(to: position)
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }
    func numberOfRows(in tableView: NSTableView) -> Int { rows.count }
    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        if opening { heightQueries += 1 }
        return rows[row]?.isPinned == false ? 28 : 24
    }
    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool { rows[row] != nil }
    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool { rows[row] == nil }
    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if opening { rowViews += 1 }
        guard let entry = rows[row] else {
            let label = CenteredLabel(labelWithString: sectionTitle(row))
            (label.cell as? CenteredLabelCell)?.isAccessibilityHeading = true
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
        let id = entry.id
        cell.spokenLabel = { [weak self] in self?.rowAccessibilityLabel(at: row, expectedID: id) }
        cell.showMenu = { [weak self] in self?.showItemMenuFromAccessibility(for: id) ?? false }
        cell.sourceIcon = appIcon(entry.sourceApp.bundleID)
        cell.setLabel(entry.label)
        cell.timeLabel.stringValue = relative(entry.lastUsedAt)
        let showsThumbnail = entry.kind == .image && !entry.isSecret
        let mask = showsThumbnail ? nil : maskLabel(for: entry)
        let image = showsThumbnail && !shareMode && (isVisible || opening) ? model.thumbnails.cached(id) : nil
        cell.showContent(id: id, value: mask == nil ? entry.preview : "", query: search.stringValue, mask: mask,
                         imagePinned: showsThumbnail ? entry.isPinned : nil, thumbnail: image)
        if showsThumbnail, image == nil { queueThumbnailRefresh() }
        cell.applySelection(tableView.isRowSelected(row))
        return cell
    }
    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        guard rows[row] != nil else { return HistorySectionRow() }
        let view = HistorySelectionRow()
        view.showMenu = { [weak self, weak view] in
            guard let self, let view else { return false }
            let row = table.row(for: view)
            guard rows.indices.contains(row), let current = rows[row]?.id else { return false }
            return showItemMenuFromAccessibility(for: current)
        }
        return view
    }
    private func sectionTitle(_ row: Int) -> String {
        row == 0 ? L10n.text("Pinned", comment: "Pinned section") : L10n.text("History", comment: "History section")
    }
    private func rowAccessibilityLabel(at row: Int, expectedID: ItemID? = nil) -> String? {
        guard isVisible, rows.indices.contains(row), let id = rows[row]?.id,
              expectedID == nil || expectedID == id,
              let entry = model.index.entry(for: id) else { return nil }
        let l10n = L10n.current
        let isRevealed = revealIsActive(for: id)
        return RowAccessibilityText.label(for: entry, pinIndex: entry.isPinned ? row : nil, isRevealed: isRevealed,
            shareMode: shareMode, relativeTime: l10n.accessibilityRelative(RelativeTime(entry.lastUsedAt)),
            appName: entry.sourceApp.name ?? L10n.text("Unknown app", comment: "Missing source app name"),
            content: rowAccessibilityContent(for: entry, revealed: isRevealed), kindName: l10n.accessibilityKind,
            secretText: l10n.accessibilitySecret, pinText: l10n.accessibilityPin)
    }
    private func rowAccessibilityContent(for entry: IndexEntry, revealed: Bool) -> String {
        switch entry.kind {
        case .text:
            if revealed { return preview.textView?.string ?? "" }
            return model.index.accessibilityFirstLine(for: entry.id) ?? entry.preview
        case .image:
            return revealed ? preview.summary ?? "" : L10n.current.accessibilityImage(dimensions: entry.preview)
        case .file:
            return revealed ? preview.summary ?? "" : entry.preview
        }
    }
    private func announceSelection() {
        AccessibilityAnnouncement.post(rowAccessibilityLabel(at: table.selectedRow), in: self)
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
        if let selection, let row = rowForItem(at: selection) {
            table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
    }
    private func rowForItem(at index: Int) -> Int? {
        guard items.indices.contains(index) else { return nil }
        return rows.firstIndex { $0?.id == items[index].id }
    }
    private func formattedSize(_ bytes: Int64) -> String {
        L10n.current.size(bytes)
    }
    private func relative(_ date: Date) -> String {
        L10n.current.relative(RelativeTime(date))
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
    private func historyChanged() {
        let generationChanged = historyGeneration != model.captureGeneration
        if generationChanged {
            historyGeneration = model.captureGeneration
            orderOut(nil)
            clearHistoryCaches()
            icons.removeAll()
            search.stringValue = ""
            lastQuery = nil
        }
        resultsDirty = true
        func canCache(_ id: ItemID) -> Bool { model.index.entry(for: id)?.isSecret == false }
        cache = cache.filter { canCache($0.key) }
        cacheOrder.removeAll { !canCache($0) }
        fileCounts = fileCounts.filter { canCache($0.key) }
        fileSizes = fileSizes.filter { canCache($0.key) }
        if let id = selected?.id, model.index.entry(for: id)?.isSecret != selected?.isSecret {
            cancelPreviewLoad()
            cancelPaste()
            cancelRevealLoad()
            refrost()
            clearRenderedPreview()
        }
        if opening || labelEdit != nil || draggingPin {
            refreshVisibleThumbnails(requestMissing: false)
            // A newly classified secret has to be masked even during a deferred table reload.
            var masked = false
            for row in rows.indices {
                guard let previous = rows[row], !previous.isSecret,
                      let current = model.index.entry(for: previous.id), current.isSecret else { continue }
                rows[row] = current
                let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? HistoryRow
                cell?.showContent(id: current.id, value: "", query: "", mask: current.secretMaskLabel)
                masked = true
            }
            if masked {
                items = rows.compactMap { $0 }
                if selected?.isSecret == true { updatePreview() }
            }
            return
        }
        reload(preserve: true, forceFullReload: generationChanged)
        if !isVisible { prepareOffscreen() }
    }
    private func cancelPreviewLoad() {
        previewLoad?.cancel()
        previewLoad = nil
    }
    private func cancelPaste() {
        pasteRequest = nil
        if pasteLoad != nil { authContext?.invalidate() }
        pasteLoad?.cancel()
        pasteLoad = nil
    }
    private func cancelRevealLoad() {
        if revealLoad != nil { authContext?.invalidate() }
        revealLoad?.cancel()
        revealLoad = nil
    }
    private func clearRenderedPreview() {
        preview.textView = nil
        preview.summary = nil
        frostedPreview?.reset()
        frostedPreview?.removeFromSuperview()
        frostedPreview = nil
        for view in preview.subviews {
            if let scroll = view as? NSScrollView {
                (scroll.documentView as? NSTextView)?.string = ""
                scroll.documentView = nil
            }
            (view as? NSImageView)?.image = nil
            view.removeFromSuperview()
        }
        renderedID = nil
    }
    private func updatePreview() {
        let entry = selected
        preview.setAccessibilityElement(entry != nil)
        if selectedID != entry?.id {
            cancelPaste()
            cancelPreviewLoad()
            cancelRevealLoad()
            refrost()
        }
        let pinned = entry?.isPinned == true
        let canReveal = entry.map { shareMode || $0.isSecret } ?? false
        let secret = entry?.isSecret == true
        let hintChanged = hintIsPinned != pinned || hintCanReveal != canReveal || hintIsSecret != secret
        if hintIsPinned != pinned {
            hintIsPinned = pinned
            pinHint.stringValue = pinned ? L10n.text("Unpin", comment: "Unpin key hint")
                : L10n.text("Pin", comment: "Pin key hint")
        }
        hintCanReveal = canReveal
        if hintIsSecret != secret {
            hintIsSecret = secret
            secretHint.stringValue = ItemAction.secret.title(pinned: pinned, secret: secret, trusted: trusted)
        }
        if hintChanged { layoutFooterHints() }
        guard let entry else {
            header.stringValue = ""; selectedID = nil
            clearRenderedPreview()
            return
        }
        selectedID = entry.id
        updateHeader(entry)
        if renderedID != entry.id { clearRenderedPreview() }
        guard shareMode || (!opening && isVisible) else { return }
        if let mask = maskLabel(for: entry) {
            if revealed?.id == entry.id {
                refreshRevealedRow()
            } else if let frostedPreview {
                frostedPreview.update(maskLabel: mask, selected: false, requiresAuthentication: entry.isSecret)
            } else {
                clearRenderedPreview()
                let frost = makeFrost(mask: mask, requiresAuthentication: entry.isSecret)
                frostedPreview = frost
                previewRegion.addSubview(frost)
                renderedID = entry.id
            }
            return
        }
        if frostedPreview != nil { clearRenderedPreview() }
        if renderedID == entry.id, renderedSize == preview.bounds.size { return }
        clearRenderedPreview()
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
                guard !self.shareMode, self.selectedID == id, model.index.entry(for: id)?.isSecret == false else { return }
                self.cache[id] = content; self.cacheOrder.append(id)
                while self.cacheOrder.count > 3 { self.cache.removeValue(forKey: self.cacheOrder.removeFirst()) }
                self.updatePreview()
            } catch {
                guard !Task.isCancelled, let self else { return }
                previewLoad = nil
                logger.error("content error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
                if isVisible, selectedID == id { showNotice(.previewFailed) }
            }
        }
    }
    private func updateHeader(_ entry: IndexEntry) {
        header.stringValue = headerParts(entry, time: relative(entry.lastUsedAt)).joined(separator: " · ")
        let visible = revealed?.id == entry.id
        visibilityLabel.isHidden = !visible
        header.frame.size.width = previewHeaderWidth
    }
    private var previewHeaderWidth: CGFloat {
        max(0, root.bounds.width - 336 - (visibilityLabel.isHidden ? 0 : 96))
    }
    private func headerParts(_ entry: IndexEntry, time: String) -> [String] {
        var parts = [entry.sourceApp.name ?? L10n.text("Unknown app", comment: "Missing source app name"), time]
        if entry.kind == .file, !entry.isSecret, !shareMode {
            if let count = fileCounts[entry.id], count > 1 {
                parts.append(L10n.text("\(count) files", comment: "File count in preview header"))
            } else if let size = fileSizes[entry.id] { parts.append(formattedSize(size)) }
        } else { parts.append(formattedSize(Int64(entry.byteSize))) }
        return parts
    }
    private func maskLabel(for entry: IndexEntry) -> String? {
        if entry.isSecret { return entry.secretMaskLabel }
        return shareMode ? "••••" : nil
    }
    private func revealIsActive(for id: ItemID) -> Bool {
        guard selected?.id == id, let revealed, revealed.id == id else { return false }
        return ContinuousClock.now < revealed.deadline
    }
    private func previewAccessibilityValue() -> String? {
        guard isVisible, let id = selected?.id, let entry = model.index.entry(for: id) else { return nil }
        if shareMode || (entry.isSecret && !revealIsActive(for: id)) {
            return L10n.text("Hidden", comment: "VoiceOver value for a masked preview")
        }
        guard renderedID == id else { return nil }
        return preview.textView?.string ?? preview.summary
    }
    private func makeFrost(mask: String, requiresAuthentication: Bool) -> FrostView {
        let frost = FrostView(style: .pane, maskLabel: mask, requiresAuthentication: requiresAuthentication,
                              reveal: { [weak self] in self?.revealSelected() })
        frost.frame = previewRegion.bounds
        frost.autoresizingMask = [.width, .height]
        return frost
    }
    private func authenticate(reason: String, requiresPasteTarget: Bool = false) async -> Bool {
        guard authContext == nil else { return false }
        let context = LAContext()
        let activation = AuthenticationActivation()
        defer { activation.stop() }
        authContext = context
        let result: AuthenticationResult
        do {
            result = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) ? .accepted : .failed
        } catch let error as LAError {
            switch error.code {
            case .userCancel, .userFallback, .appCancel, .systemCancel: result = .cancelled
            default: result = .failed
            }
        } catch {
            result = .failed
        }
        let settledFrom = ContinuousClock.now
        context.invalidate()
        await Task { await settleAuthenticationFocus(context, activation: activation, start: settledFrom) }.value
        let front = activation.front
        let ownsPrompt = authContext === context
        let dismissed = !ownsPrompt || !isVisible
        let panel = PanelAuthenticationFocus.disposition(front: activation.movedAway ? .other : front,
                                                          closedDuringPrompt: dismissed)
        let outcome = dismissed || Task.isCancelled ? AuthenticationResult.cancelled : result
        if ownsPrompt {
            if panel == .closed, isVisible { orderOut(nil) }
            else { authContext = nil }
        }
        let elapsed = settledFrom.duration(to: .now).components
        let settleMS = elapsed.seconds * 1_000 + elapsed.attoseconds / 1_000_000_000_000_000
        logger.info("auth_prompt result=\(outcome.rawValue, privacy: .public) front_after=\(front.rawValue, privacy: .public) panel=\(panel.rawValue, privacy: .public) settle_ms=\(settleMS, privacy: .public)")
        return outcome == .accepted && panel == .kept && isKeyWindow && (!requiresPasteTarget || front != .system)
    }
    private enum AuthenticationResult: String {
        case accepted, failed, cancelled
    }
    private func settleAuthenticationFocus(_ context: LAContext, activation: AuthenticationActivation,
                                           start: ContinuousClock.Instant) async {
        var settling = PanelAuthenticationFocus.Settling()
        let deadline = start + PanelAuthenticationFocus.Settling.limit
        while authContext === context, isVisible {
            let front = activation.front
            guard !activation.movedAway, front != .other else { return }
            let now = ContinuousClock.now
            let settled = settling.isSettled(front: front, isKey: isKeyWindow, elapsed: start.duration(to: now))
            if !isKeyWindow, front != .system || settled { makeKeyAndOrderFront(nil) }
            if settled { return }
            try? await ContinuousClock().sleep(until: min(now + .milliseconds(25), deadline))
        }
    }
    private func activeEntry(_ id: ItemID, secret: Bool) -> IndexEntry? {
        guard isVisible, selectedID == id, let entry = model.index.entry(for: id), entry.isSecret == secret,
              entry.expiresAt.map({ $0 > Date() }) ?? true else { return nil }
        return entry
    }
    private func revealSelected() {
        guard !changingHistory, labelEdit == nil, authContext == nil, revealLoad == nil, pasteRequest == nil,
              let selected, let entry = activeEntry(selected.id, secret: selected.isSecret),
              let mask = maskLabel(for: entry) else { return }
        let id = entry.id
        let secret = entry.isSecret
        if revealed?.id == id { refrost(); updatePreview(); return }
        revealLoad = Task { [weak self, model] in
            guard !Task.isCancelled, let self else { return }
            defer { if !Task.isCancelled { self.revealLoad = nil } }
            if secret, !revealWithoutAuth {
                let reason = L10n.text("reveal a secret", comment: "Device owner authentication reason for revealing history")
                guard await authenticate(reason: reason) else { return }
            }
            guard !Task.isCancelled, activeEntry(id, secret: secret) != nil else { return }
            do {
                let content = try await model.content(of: id, allowSecret: secret)
                guard !Task.isCancelled, let entry = activeEntry(id, secret: secret) else { return }
                installReveal(entry, content: content, mask: mask)
            } catch {
                guard !Task.isCancelled else { return }
                logger.error("reveal error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
                if isVisible, selectedID == id { showNotice(.revealFailed) }
            }
        }
    }
    private func installReveal(_ entry: IndexEntry, content: [Representation], mask: String) {
        let frost = frostedPreview ?? makeFrost(mask: mask, requiresAuthentication: entry.isSecret)
        if frost.superview == nil { previewRegion.addSubview(frost) }
        frostedPreview = frost
        let rowSummary: String
        switch entry.kind {
        case .text:
            let data = content.first { $0.type == CapturePolicy.plainType }?.data
            let text = data.flatMap { String(data: $0, encoding: .utf8) } ?? ""
            rowSummary = String(text.prefix(200)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        case .image:
            let dimensions = content.first { $0.type == "public.png" }.map { CapturePolicy.pixelSize($0.data) } ?? ""
            rowSummary = L10n.text("Image", comment: "Image row kind") + " " + dimensions
        case .file:
            let data = content.first { $0.type == CapturePolicy.fileType }?.data
            let urls = data.flatMap { try? PastePlan.fileURLs($0) } ?? []
            rowSummary = String(urls.map(\.lastPathComponent).joined(separator: ", ").prefix(200))
        }
        render(entry, content)
        let deadline = ContinuousClock.now + .seconds(RevealHairline.duration)
        revealed = (entry.id, rowSummary, deadline)
        previewRegion.layoutSubtreeIfNeeded()
        frost.defrost(revealing: preview)
        refreshRevealedRow(animated: true)
        updateHeader(entry)
        updateVisibilityCountdown()
        showVisibilityHairline(until: deadline)
        AccessibilityAnnouncement.post(L10n.text("Revealed", comment: "VoiceOver announcement when a reveal or peek begins"), in: self)
        revealTimer = Task { [weak self] in
            for seconds in stride(from: 4, through: 0, by: -1) {
                do { try await ContinuousClock().sleep(until: deadline - .seconds(seconds)) }
                catch { return }
                guard !Task.isCancelled, let self else { return }
                if seconds == 0 || ContinuousClock.now >= deadline {
                    self.refrost()
                    self.updatePreview()
                    return
                }
                self.updateVisibilityCountdown()
            }
        }
    }
    private func refreshRevealedRow(animated: Bool = false) {
        guard let revealed, table.selectedRow >= 0,
              let cell = table.view(atColumn: 0, row: table.selectedRow, makeIfNecessary: false) as? HistoryRow,
              cell.representedID == revealed.id else { return }
        if let revealedRow, revealedRow !== cell, revealedRow.representedID == revealed.id { revealedRow.refrost() }
        revealedRow = cell
        cell.reveal(revealed.rowSummary, monospaced: selected?.isSecret == true && selected?.kind == .text,
                    animated: animated, deadline: revealed.deadline)
    }
    private func updateVisibilityCountdown() {
        guard let revealed else { return }
        let remaining = ContinuousClock.now.duration(to: revealed.deadline).components
        let seconds = max(1, Int(remaining.seconds) + (remaining.attoseconds > 0 ? 1 : 0))
        visibilityLabel.stringValue = L10n.text("Visible · \(seconds) s", comment: "Seconds left before a secret is masked again")
        visibilityLabel.textColor = .labelColor
    }
    private func showVisibilityHairline(until deadline: ContinuousClock.Instant) {
        let top = columnLine.frame.maxY
        let hairline = RevealHairline(frame: NSRect(x: headerLine.frame.minX, y: top - 2,
                                                   width: headerLine.frame.width, height: 2))
        root.addSubview(hairline, positioned: .above, relativeTo: nil)
        hairline.show(until: deadline, color: .secondaryLabelColor)
        visibilityHairline = hairline
    }
    private func refrost() {
        guard let revealed else { return }
        revealTimer?.cancel()
        revealTimer = nil
        if let revealedRow, revealedRow.representedID == revealed.id { revealedRow.refrost() }
        revealedRow = nil
        self.revealed = nil
        visibilityHairline?.removeFromSuperview()
        visibilityHairline = nil
        visibilityLabel.isHidden = true
        visibilityLabel.stringValue = ""
        clearRenderedPreview()
        AccessibilityAnnouncement.post(L10n.text("Hidden again", comment: "VoiceOver announcement when a reveal or peek ends"), in: self)
    }
    private func render(_ entry: IndexEntry, _ content: [Representation]) {
        renderedID = entry.id; renderedSize = preview.bounds.size
        switch entry.kind {
        case .text:
            let text = content.first { $0.type == CapturePolicy.plainType }.flatMap { String(data: $0.data, encoding: .utf8) } ?? ""
            var body = preview.bounds
            if entry.isSecret, let label = entry.label {
                let title = CenteredLabel(labelWithString: label)
                title.font = .systemFont(ofSize: 17, weight: .semibold)
                title.lineBreakMode = .byTruncatingTail
                title.frame = NSRect(x: 0, y: body.maxY - 28, width: body.width, height: 28)
                title.autoresizingMask = [.width, .minYMargin]
                preview.addSubview(title)
                body.size.height -= 36
            }
            let view = NSTextView(frame: body)
            view.setAccessibilityElement(false)
            view.isEditable = false; view.isSelectable = !entry.isSecret && !shareMode; view.drawsBackground = false; view.textContainerInset = .zero
            view.textContainer?.lineFragmentPadding = 0
            view.font = entry.isSecret ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 12)
            view.textColor = .labelColor
            let paragraph = NSMutableParagraphStyle()
            paragraph.minimumLineHeight = 16
            paragraph.maximumLineHeight = 16
            view.defaultParagraphStyle = paragraph; view.string = String(text.prefix(100_000))
            let scroller = NSScrollView(frame: body); scroller.drawsBackground = false; scroller.hasVerticalScroller = true; scroller.autohidesScrollers = true
            scroller.autoresizingMask = [.width, .height]
            scroller.documentView = view; view.isVerticallyResizable = true
            view.autoresizingMask = [.width]
            view.textContainer?.widthTracksTextView = true
            preview.addSubview(scroller)
            preview.textView = view
        case .image:
            let view = NSImageView(frame: preview.bounds.insetBy(dx: 0, dy: 28))
            view.autoresizingMask = [.width, .height]
            view.imageScaling = .scaleProportionallyUpOrDown
            view.image = content.first { $0.type == "public.png" }.flatMap { NSImage(data: $0.data) }
            preview.addSubview(view)
            let dimensions = entry.isSecret ? content.first { $0.type == "public.png" }.map { CapturePolicy.pixelSize($0.data) } ?? "" : entry.preview
            if !shareMode { preview.summary = L10n.current.accessibilityImage(dimensions: dimensions) }
            let caption = NSTextField(labelWithString: dimensions); caption.textColor = .secondaryLabelColor
            caption.alignment = .center; caption.frame = NSRect(x: 0, y: 0, width: preview.bounds.width, height: 24)
            caption.autoresizingMask = [.width]
            preview.addSubview(caption)
        case .file:
            guard let rep = content.first(where: { $0.type == CapturePolicy.fileType }), let urls = try? PastePlan.fileURLs(rep.data) else { return }
            if !shareMode { preview.summary = urls.map(\.lastPathComponent).joined(separator: ", ") }
            let size = urls.count == 1 ? urls.first.flatMap { FilePreview.fileSize($0) } : nil
            if !entry.isSecret, !shareMode {
                fileCounts[entry.id] = urls.count
                fileSizes[entry.id] = size
                updateHeader(entry)
            }
            let scroller = FilePreview.make(urls: urls, bounds: preview.bounds, singleFileSize: size, sizeString: formattedSize)
            scroller.autoresizingMask = [.width, .height]
            preview.addSubview(scroller)
        }
    }
    @objc private func clicked() {
        guard !suppressDragClick, labelEdit == nil,
              NSApp.currentEvent?.modifierFlags.contains(.control) != true,
              rows.indices.contains(table.clickedRow), rows[table.clickedRow] != nil else { return }
        let flags: NSEvent.ModifierFlags = NSApp.currentEvent?.modifierFlags.contains(.command) == true ? [.command] : []
        useSelected(flags: flags, start: CACurrentMediaTime())
    }
    private func useSelected(flags: NSEvent.ModifierFlags, start: CFTimeInterval) {
        guard !changingHistory, pasteRequest == nil, authContext == nil, let id = selected?.id,
              let entry = model.index.entry(for: id), activeEntry(id, secret: entry.isSecret) != nil else { return }
        cancelRevealLoad()
        if !entry.isSecret, let content = cache[id] {
            finishPaste(entry: entry, content: content, flags: flags, start: start)
            return
        }
        // Paste requests the selected item directly, independently of preview rendering.
        cancelPreviewLoad()
        let request = UUID()
        pasteRequest = request
        pasteLoad = Task { [weak self, model] in
            guard !Task.isCancelled, let self else { return }
            defer {
                if pasteRequest == request { pasteRequest = nil; pasteLoad = nil }
            }
            if entry.isSecret, SecretSettings(defaults: defaults).requireAuthToPasteSecrets {
                refrost()
                updatePreview()
                let reason = L10n.text("paste a secret", comment: "Device owner authentication reason for pasting history")
                guard await authenticate(reason: reason, requiresPasteTarget: !flags.contains(.command)) else { return }
            }
            guard !Task.isCancelled, activeEntry(id, secret: entry.isSecret) != nil else { return }
            do {
                let content = try await model.content(of: id, allowSecret: entry.isSecret)
                guard !Task.isCancelled, pasteRequest == request, let current = activeEntry(id, secret: entry.isSecret) else { return }
                pasteLoad = nil
                pasteRequest = nil
                finishPaste(entry: current, content: content, flags: flags, start: start)
            } catch {
                guard !Task.isCancelled, isVisible, pasteRequest == request else { return }
                NSSound.beep()
                logger.error("paste error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
                showNotice(.pasteFailed)
            }
        }
    }
    private func finishPaste(entry: IndexEntry, content: [Representation], flags: NSEvent.ModifierFlags, start: CFTimeInterval) {
        do {
            let plan = try PastePlan(kind: entry.kind, representations: content,
                                     mode: flags.contains(.shift) ? .plainText : .normal, isSecret: entry.isSecret)
            let autoPaste = !flags.contains(.command) && trusted
            guard PasteEngine.use(plan, autoPaste: autoPaste, start: start, target: pasteTarget, benchmark: pasteBenchmark,
                                  closePanel: { orderOut(nil) }) else {
                NSSound.beep(); logger.error("paste error=writeFailed")
                showNotice(.pasteFailed)
                return
            }
            Task { await model.markUsed(entry.id) }
        } catch {
            NSSound.beep(); logger.error("paste error=invalidPlan")
            showNotice(.pasteFailed)
        }
    }
    private func showNotice(_ notice: Notice) {
        noticeTimer?.cancel()
        self.notice = notice
        let message = notice.message
        footerNotice.stringValue = message
        footer.isHidden = true
        footerNotice.isHidden = false
        AccessibilityAnnouncement.post(message, in: self)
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
        cancelPaste()
        cancelRevealLoad()
        Task { [weak self, model] in
            defer {
                self?.changingHistory = false
                self?.savingLabelID = nil
                self?.togglingSecretID = nil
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
                } else {
                    self.showNotice(.changeFailed)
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
        let placeholder = L10n.text("Label", comment: "Inline history label placeholder")
        field.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: NSColor.placeholderTextColor, .font: font
        ])
        field.setAccessibilityLabel(placeholder)
        field.delegate = self
        cancelPaste()
        cancelRevealLoad()
        refrost()
        updatePreview()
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
    private func canPerform(_ action: ItemAction) -> Bool {
        guard !changingHistory, labelEdit == nil, authContext == nil, let entry = selected,
              let current = activeEntry(entry.id, secret: entry.isSecret) else { return false }
        if action.isPaste { return pasteRequest == nil }
        if action == .reveal {
            return revealLoad == nil && pasteRequest == nil && maskLabel(for: current) != nil
        }
        return true
    }

    private func performItemAction(_ action: ItemAction, isRepeat: Bool = false) {
        if action != .delete { clearNotice() }
        guard canPerform(action), !isRepeat || action.isPaste, let entry = selected else { return }
        switch action {
        case .paste, .copy, .plainText:
            useSelected(flags: action.shortcut.modifiers, start: CACurrentMediaTime())
        case .pin:
            changeHistory(for: entry.id) { try await $0.togglePin(entry.id) }
        case .secret:
            togglingSecretID = entry.id
            changeHistory(for: entry.id) { try await $0.toggleSecret(entry.id) }
        case .rename: beginLabelEdit()
        case .reveal: revealSelected()
        case .delete: deleteSelected()
        }
    }

    private func showItemMenuFromAccessibility(for id: ItemID) -> Bool {
        guard isVisible, activeItemMenu == nil else { return false }
        // Return the accessibility action before AppKit starts its menu tracking loop.
        Task { [weak self] in _ = self?.showItemMenu(for: id) }
        return true
    }

    private func showItemMenu(for id: ItemID, at point: NSPoint? = nil) -> Bool {
        guard isVisible, activeItemMenu == nil, authContext == nil else { return false }
        if labelEdit != nil { endLabelEdit(focusSearch: true) }
        guard let row = rows.firstIndex(where: { $0?.id == id }), let entry = rows[row] else { return false }
        lastPointerScreenLocation = NSEvent.mouseLocation
        table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
        if point == nil { scrollList(showing: row, from: scroll.contentView.bounds.origin) }

        let menu = HistoryItemMenu()
        menu.autoenablesItems = false
        for action in ItemAction.allCases {
            if action == .reveal, maskLabel(for: entry) == nil || revealIsActive(for: id) { continue }
            if action == .pin || action == .delete { menu.addItem(.separator()) }
            let shortcut = action.shortcut
            let item = NSMenuItem(title: action.title(pinned: entry.isPinned, secret: entry.isSecret, trusted: trusted),
                                  action: #selector(chooseItemAction(_:)), keyEquivalent: shortcut.equivalent)
            item.target = self
            item.tag = action.rawValue
            item.keyEquivalentModifierMask = shortcut.modifiers
            item.allowsAutomaticKeyEquivalentLocalization = false
            item.isEnabled = canPerform(action)
            menu.addItem(item)
        }
        activeItemMenu = menu
        menuChoice = nil
        let rect = table.rect(ofRow: row)
        menu.popUp(positioning: nil, at: point ?? NSPoint(x: rect.minX + 8, y: rect.maxY), in: table)
        activeItemMenu = nil
        lastPointerScreenLocation = NSEvent.mouseLocation
        if !isKeyWindow, isVisible {
            if NSWorkspace.shared.frontmostApplication?.processIdentifier == pasteTarget { makeKey() }
            else { orderOut(nil) }
        }
        if selectedID == id, let menuChoice { performItemAction(menuChoice) }
        menuChoice = nil
        return true
    }

    @objc private func chooseItemAction(_ item: NSMenuItem) {
        guard activeItemMenu != nil else { return }
        // Return and Space can choose the highlighted item through normal menu navigation.
        // A modified shortcut sent through native tracking still uses the physical key code.
        if let event = NSApp.currentEvent, event.type == .keyDown,
           !event.modifierFlags.contains(.control),
           !event.modifierFlags.intersection([.command, .shift, .option]).isEmpty {
            _ = handleItemMenuKey(event)
            return
        }
        menuChoice = ItemAction(rawValue: item.tag)
    }

    private func handleItemMenuKey(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard !flags.isEmpty, let action = ItemAction(keyCode: Int(event.keyCode), flags: flags) else { return false }
        if !event.isARepeat, canPerform(action) {
            menuChoice = action
            activeItemMenu?.cancelTracking()
        }
        return true
    }

    private func handleResizeEvent(_ event: NSEvent) -> Bool {
        guard let visible = visibleScreenFrame, let surface = contentView as? PanelResizeSurface else { return false }
        if event.type == .leftMouseDown,
           let edges = surface.resizeEdges(at: surface.convert(event.locationInWindow, from: nil)) {
            resizeDrag = (edges, NSEvent.mouseLocation, frame)
            return true
        }
        guard let drag = resizeDrag else { return false }
        if event.type == .leftMouseUp {
            resizeDrag = nil
            if frame.size != drag.frame.size {
                let previous = preferredSize
                let remembered = NSSize(width: frame.width == drag.frame.width ? previous.width : frame.width,
                                        height: frame.height == drag.frame.height ? previous.height : frame.height)
                defaults.set(NSStringFromSize(remembered), forKey: Self.sizeKey)
                updatePreview()
                invalidateShadow()
            }
            lastPointerScreenLocation = NSEvent.mouseLocation
            return true
        }
        guard event.type == .leftMouseDragged else { return false }
        let pointer = NSEvent.mouseLocation
        let dx = pointer.x - drag.pointer.x, dy = pointer.y - drag.pointer.y
        let minWidth = min(Self.minimumSize.width, visible.width)
        let minHeight = min(Self.minimumSize.height, visible.height)
        var next = drag.frame
        switch drag.edges {
        case .left, .topLeft, .bottomLeft:
            next.origin.x = max(visible.minX, min(drag.frame.minX + dx, drag.frame.maxX - minWidth))
            next.size.width = drag.frame.maxX - next.minX
        case .right, .topRight, .bottomRight:
            next.size.width = max(minWidth, min(drag.frame.width + dx, visible.maxX - drag.frame.minX))
        default: break
        }
        switch drag.edges {
        case .bottom, .bottomLeft, .bottomRight:
            next.origin.y = max(visible.minY, min(drag.frame.minY + dy, drag.frame.maxY - minHeight))
            next.size.height = drag.frame.maxY - next.minY
        case .top, .topLeft, .topRight:
            next.size.height = max(minHeight, min(drag.frame.height + dy, visible.maxY - drag.frame.minY))
        default: break
        }
        if next != frame {
            setFrame(next, display: false, animate: false)
            layoutPanel()
            displayIfNeeded()
        }
        return true
    }

    override func sendEvent(_ event: NSEvent) {
        if authContext != nil {
            if event.type == .keyDown, Int(event.keyCode) == kVK_Escape { orderOut(nil) }
            return
        }
        if event.type == .keyDown, event.keyCode == UInt16(kVK_ANSI_Comma),
           event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command {
            if !event.isARepeat { orderOut(nil); showClipnoirSettings() }
            return
        }
        if activeItemMenu != nil {
            if event.type != .keyDown || !handleItemMenuKey(event) { super.sendEvent(event) }
            return
        }
        if handleResizeEvent(event) { return }
        if event.type == .rightMouseDown || (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) {
            let point = table.convert(event.locationInWindow, from: nil)
            if table.visibleRect.contains(point) {
                let row = table.row(at: point)
                if rows.indices.contains(row), let id = rows[row]?.id, showItemMenu(for: id, at: point) { return }
            }
        }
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
            if let action = ItemAction(keyCode: key, flags: flags) {
                performItemAction(action, isRepeat: event.isARepeat)
                return
            }
            clearNotice()
            switch (flags, key) {
            case ([.option, .command], kVK_UpArrow):
                moveSelectedPin(by: -1); return
            case ([.option, .command], kVK_DownArrow):
                moveSelectedPin(by: 1); return
            default: break
            }
            if flags == .command, let n = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5, kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9].firstIndex(of: key) {
                if let row = rowForItem(at: n) {
                    let previous = table.selectedRow
                    table.selectRowIndexes(IndexSet(integer: row), byExtendingSelection: false)
                    if previous != row { announceSelection() }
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
                        let previous = table.selectedRow
                        let current = selectable.firstIndex(of: previous) ?? 0
                        let next = max(0, min(selectable.count - 1, current + (key == kVK_UpArrow ? -1 : 1)))
                        table.selectRowIndexes(IndexSet(integer: selectable[next]), byExtendingSelection: false)
                        table.scrollRowToVisible(selectable[next])
                        if previous != selectable[next] { announceSelection() }
                    }
                    return
                case kVK_Return, kVK_ANSI_KeypadEnter:
                    useSelected(flags: flags, start: CACurrentMediaTime()); return
                case kVK_Tab where !flags.contains(.command):
                    segments.selectedSegment = (flags.contains(.shift) ? filter.previous : filter.next).rawValue
                    filterChanged()
                    return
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

@MainActor
private final class HistoryItemMenu: NSMenu {
    // These equivalents are printed next to the commands. The panel owns shortcut dispatch.
    override func performKeyEquivalent(with event: NSEvent) -> Bool { false }
}

@MainActor
private final class PanelResizeSurface: NSView {
    private static let grip: CGFloat = 4
    // The corner hit regions extend into the opaque part of the rounded surface.
    private static let cornerGrip: CGFloat = 12

    private var resizeRegions: [(NSCursor.FrameResizePosition, NSRect)] {
        let grip = Self.grip, corner = Self.cornerGrip
        let right = bounds.maxX - corner, top = bounds.maxY - corner
        let width = bounds.width - 2 * corner, height = bounds.height - 2 * corner
        return [
            (.bottomLeft, NSRect(x: 0, y: 0, width: corner, height: corner)),
            (.bottomRight, NSRect(x: right, y: 0, width: corner, height: corner)),
            (.topLeft, NSRect(x: 0, y: top, width: corner, height: corner)),
            (.topRight, NSRect(x: right, y: top, width: corner, height: corner)),
            (.left, NSRect(x: 0, y: corner, width: grip, height: height)),
            (.right, NSRect(x: bounds.maxX - grip, y: corner, width: grip, height: height)),
            (.bottom, NSRect(x: corner, y: 0, width: width, height: grip)),
            (.top, NSRect(x: corner, y: bounds.maxY - grip, width: width, height: grip))
        ]
    }

    func resizeEdges(at point: NSPoint) -> NSCursor.FrameResizePosition? {
        resizeRegions.first { $0.1.contains(point) }?.0
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        for (edges, rect) in resizeRegions {
            addCursorRect(rect, cursor: .frameResize(position: edges, directions: .all))
        }
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        window?.invalidateCursorRects(for: self)
    }
}

@MainActor
private final class FooterKeycapsView: NSView {
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? { [] }
    override func accessibilityHitTest(_ point: NSPoint) -> Any? { nil }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

@MainActor
private final class HistoryPreviewContent: NSView {
    var spokenValue: (() -> String?)?
    weak var textView: NSTextView?
    var summary: String?

    override func accessibilityValue() -> Any? { spokenValue?() }
    override func accessibilityChildren() -> [Any]? { [] }
    override func accessibilityHitTest(_ point: NSPoint) -> Any? {
        MainActor.assumeIsolated { () -> NSView? in isAccessibilityElement() ? self : nil }
    }
    override func didAddSubview(_ subview: NSView) {
        super.didAddSubview(subview)
        subview.setAccessibilityHidden(true)
    }
}

@MainActor
private final class AuthenticationActivation {
    private let workspace = NSWorkspace.shared
    private let policy: PanelAuthenticationFocus
    private var observer: NSObjectProtocol?
    private(set) var movedAway = false

    init() {
        policy = PanelAuthenticationFocus(previousApp: workspace.frontmostApplication?.processIdentifier,
                                          clipnoirApp: ProcessInfo.processInfo.processIdentifier)
        observer = workspace.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
                                                              object: nil, queue: .main) { [weak self] event in
            guard let app = event.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.classify(app) == .other { self.movedAway = true }
            }
        }
    }

    var front: PanelAuthenticationFocus.Front { classify(workspace.frontmostApplication) }

    func stop() {
        if let observer { workspace.notificationCenter.removeObserver(observer) }
        observer = nil
    }

    private func classify(_ app: NSRunningApplication?) -> PanelAuthenticationFocus.Front {
        let identifier = app?.bundleIdentifier?.lowercased()
        let executable = app?.executableURL
        let systemAuthExecutable = executable?.path.hasPrefix("/System/Library/") == true
            && (executable?.lastPathComponent == "coreautha" || executable?.lastPathComponent == "SecurityAgent")
        let isSystemPrompt = identifier == "com.apple.localauthentication.uiagent" || identifier == "com.apple.securityagent"
            || systemAuthExecutable
        return policy.classify(afterApp: app?.processIdentifier, isRegular: app?.activationPolicy == .regular,
                               isSystemPrompt: isSystemPrompt)
    }
}
