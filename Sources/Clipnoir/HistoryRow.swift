import AppKit
import ClipnoirCore

@MainActor
final class HistoryRow: NSTableCellView {
    let contentLabel = MatchLabel()
    let timeLabel = CenteredLabel(labelWithString: "")
    let appIconView = NSImageView()
    private let content = NSView()
    private var contentLeading: NSLayoutConstraint!
    private var thumbnailSlot: HistoryThumbnailView?
    private var thumbnailWidth: NSLayoutConstraint?
    private var thumbnailHeight: NSLayoutConstraint?
    private var hasThumbnailSlot = false
    private var rowLabel: CenteredLabel?
    private var labelLayoutGuide: NSLayoutGuide?
    private var withoutLabel: NSLayoutConstraint!
    private var afterLabel: NSLayoutConstraint?
    private var frost: FrostView?
    private var maskWidth: NSLayoutConstraint?
    private var revealHairline: RevealHairline?
    private(set) var representedID: ItemID?
    private var maskLabel: String?
    private var selectionInk = false
    private var editingLabel = false
    private weak var accessibilityEditor: NSTextField?
    var spokenLabel: (() -> String?)?
    var showMenu: (() -> Bool)?
    override func accessibilityPerformShowMenu() -> Bool { showMenu?() ?? false }
    var sourceIcon: NSImage? {
        didSet {
            if oldValue !== sourceIcon { appIconView.image = sourceIcon }
        }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [appIconView, content, timeLabel] {
            view.setAccessibilityElement(false)
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        // The cell sizes this slot. Its children share the same clipped content area during the wipe.
        content.clipsToBounds = true
        contentLabel.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(contentLabel)
        contentLeading = contentLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor)
        withoutLabel = content.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8)
        timeLabel.font = .systemFont(ofSize: 11)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            appIconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            appIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            appIconView.widthAnchor.constraint(equalToConstant: 16),
            appIconView.heightAnchor.constraint(equalToConstant: 16),
            withoutLabel,
            content.trailingAnchor.constraint(equalTo: timeLabel.leadingAnchor, constant: -8),
            content.centerYAnchor.constraint(equalTo: centerYAnchor),
            content.heightAnchor.constraint(equalToConstant: 24),
            contentLeading,
            contentLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            contentLabel.topAnchor.constraint(equalTo: content.topAnchor),
            contentLabel.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            timeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            timeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            timeLabel.heightAnchor.constraint(equalToConstant: 24)
        ])
    }
    required init?(coder: NSCoder) { nil }
    // NSTableView's AXCell reads this label even though the backing view itself is ignored.
    override func accessibilityLabel() -> String? { spokenLabel?() }
    override func isAccessibilityElement() -> Bool { false }
    override func accessibilityChildren() -> [Any]? {
        guard let accessibilityEditor else { return [] }
        return NSAccessibility.unignoredChildren(from: [accessibilityEditor])
    }

    func showContent(id: ItemID, value: String, query: String, mask: String?, imagePinned: Bool? = nil, thumbnail: CGImage? = nil) {
        removeRevealHairline()
        representedID = id
        maskLabel = mask
        configureThumbnailSlot(pinned: mask == nil ? imagePinned : nil, image: thumbnail)
        contentLabel.monospaced = false
        if let mask {
            contentLabel.value = ""
            contentLabel.query = ""
            contentLabel.isHidden = true
            let surface = frost ?? installFrost(mask)
            surface.reset()
            surface.update(maskLabel: mask, selected: selectionInk)
            maskWidth?.constant = surface.minimumInlineWidth
            maskWidth?.isActive = true
            surface.isHidden = editingLabel
        } else {
            maskWidth?.isActive = false
            frost?.reset()
            frost?.isHidden = true
            contentLabel.isHidden = editingLabel
            contentLabel.value = value
            contentLabel.query = query
        }
    }
    private func configureThumbnailSlot(pinned: Bool?, image: CGImage?) {
        hasThumbnailSlot = pinned != nil
        guard let pinned else {
            contentLeading.constant = 0
            thumbnailSlot?.image = nil
            thumbnailSlot?.isHidden = true
            return
        }
        let slot = thumbnailSlot ?? installThumbnailSlot()
        let width: CGFloat = pinned ? 30 : 36
        thumbnailWidth?.constant = width
        thumbnailHeight?.constant = pinned ? 18 : 22
        contentLeading.constant = width + 8
        slot.image = image
        slot.isHidden = editingLabel
    }
    private func installThumbnailSlot() -> HistoryThumbnailView {
        let slot = HistoryThumbnailView()
        slot.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(slot)
        let width = slot.widthAnchor.constraint(equalToConstant: 36)
        let height = slot.heightAnchor.constraint(equalToConstant: 22)
        NSLayoutConstraint.activate([
            slot.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            slot.centerYAnchor.constraint(equalTo: content.centerYAnchor),
            width, height
        ])
        thumbnailSlot = slot
        thumbnailWidth = width
        thumbnailHeight = height
        return slot
    }
    func updateThumbnail(_ image: CGImage?, for id: ItemID) {
        guard representedID == id, hasThumbnailSlot else { return }
        thumbnailSlot?.image = image
    }
    private func installFrost(_ mask: String) -> FrostView {
        let surface = FrostView(style: .inline, maskLabel: mask, selected: selectionInk)
        surface.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(surface, positioned: .above, relativeTo: contentLabel)
        NSLayoutConstraint.activate([
            surface.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            surface.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            surface.topAnchor.constraint(equalTo: topAnchor, constant: 2),
            surface.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2)
        ])
        let minimum = content.widthAnchor.constraint(greaterThanOrEqualToConstant: surface.minimumInlineWidth)
        minimum.priority = NSLayoutConstraint.Priority(999)
        maskWidth = minimum
        frost = surface
        return surface
    }
    func reveal(_ value: String, monospaced: Bool, animated: Bool, deadline: ContinuousClock.Instant) {
        guard let frost, maskLabel != nil else { return }
        guard contentLabel.isHidden || contentLabel.value != value else { return }
        contentLabel.monospaced = monospaced
        contentLabel.value = value
        contentLabel.isHidden = false
        layoutSubtreeIfNeeded()
        if animated {
            frost.defrost(revealing: contentLabel)
        } else {
            frost.isHidden = true
        }
        let hairline = RevealHairline(frame: NSRect(x: 3, y: isFlipped ? bounds.height - 5 : 3,
                                                   width: max(0, bounds.width - 6), height: 2))
        hairline.autoresizingMask = [.width, isFlipped ? .minYMargin : .maxYMargin]
        addSubview(hairline, positioned: .above, relativeTo: nil)
        hairline.show(until: deadline, color: .alternateSelectedControlTextColor.withAlphaComponent(0.55))
        revealHairline = hairline
    }
    func refrost() {
        removeRevealHairline()
        guard maskLabel != nil else { return }
        contentLabel.value = ""
        contentLabel.isHidden = true
        frost?.reset()
        frost?.isHidden = editingLabel
    }
    private func removeRevealHairline() {
        revealHairline?.removeFromSuperview()
        revealHairline = nil
    }
    override func prepareForReuse() {
        super.prepareForReuse()
        spokenLabel = nil
        refrost()
        configureThumbnailSlot(pinned: nil, image: nil)
        representedID = nil
    }
    func setLabel(_ label: String?) {
        guard let label else {
            guard let rowLabel else { return }
            afterLabel?.isActive = false
            afterLabel = nil
            rowLabel.removeFromSuperview()
            self.rowLabel = nil
            if let labelLayoutGuide { removeLayoutGuide(labelLayoutGuide) }
            labelLayoutGuide = nil
            withoutLabel.isActive = true
            return
        }
        let view = rowLabel ?? installLabel()
        if view.stringValue != label { view.stringValue = label }
    }
    private func installLabel() -> CenteredLabel {
        let view = CenteredLabel(labelWithString: "")
        view.setAccessibilityElement(false)
        view.font = .systemFont(ofSize: 12, weight: .semibold)
        view.lineBreakMode = .byTruncatingTail
        view.usesSingleLineMode = true
        view.translatesAutoresizingMaskIntoConstraints = false
        addSubview(view)
        let contentArea = NSLayoutGuide()
        addLayoutGuide(contentArea)
        labelLayoutGuide = contentArea
        NSLayoutConstraint.activate([
            contentArea.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8),
            contentArea.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            contentArea.topAnchor.constraint(equalTo: content.topAnchor),
            contentArea.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: contentArea.leadingAnchor),
            view.topAnchor.constraint(equalTo: contentArea.topAnchor),
            view.bottomAnchor.constraint(equalTo: contentArea.bottomAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: contentArea.widthAnchor, multiplier: 0.55)
        ])
        withoutLabel.isActive = false
        afterLabel = content.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: 8)
        afterLabel?.isActive = true
        rowLabel = view
        return view
    }
    func showEditor(_ editor: NSTextField) {
        editingLabel = true
        accessibilityEditor = editor
        rowLabel?.isHidden = true
        contentLabel.isHidden = true
        thumbnailSlot?.isHidden = true
        frost?.isHidden = true
        editor.translatesAutoresizingMaskIntoConstraints = false
        addSubview(editor)
        NSLayoutConstraint.activate([
            editor.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8),
            editor.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            editor.topAnchor.constraint(equalTo: content.topAnchor),
            editor.bottomAnchor.constraint(equalTo: content.bottomAnchor)
        ])
        layoutSubtreeIfNeeded()
    }
    func hideEditor(_ editor: NSTextField) {
        editingLabel = false
        accessibilityEditor = nil
        editor.removeFromSuperview()
        rowLabel?.isHidden = false
        contentLabel.isHidden = maskLabel != nil
        thumbnailSlot?.isHidden = !hasThumbnailSlot
        frost?.isHidden = maskLabel == nil
    }
    override var draggingImageComponents: [NSDraggingImageComponent] {
        // Drag images can leave the protected window. Only show a generic glyph.
        let component = NSDraggingImageComponent(key: .icon)
        component.contents = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
        component.frame = appIconView.frame
        return [component]
    }
    func applySelection(_ selected: Bool) {
        selectionInk = selected
        if let maskLabel { frost?.update(maskLabel: maskLabel, selected: selected) }
        contentLabel.selected = selected
        if let rowLabel {
            let color: NSColor = selected ? .alternateSelectedControlTextColor : .labelColor
            if rowLabel.textColor != color { rowLabel.textColor = color }
        }
        let timeColor: NSColor = selected ? .alternateSelectedControlTextColor : .secondaryLabelColor
        if timeLabel.textColor != timeColor { timeLabel.textColor = timeColor }
        // Source app artwork stays full colour even on the emphasized row.
        if let cell = appIconView.cell as? NSImageCell, cell.backgroundStyle != .normal {
            cell.backgroundStyle = .normal
        }
    }
    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { applySelection(backgroundStyle == .emphasized) }
    }
}

@MainActor
private final class HistoryThumbnailView: NSView {
    var image: CGImage? {
        didSet { if oldValue !== image { needsDisplay = true } }
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        let radius: CGFloat = 3
        guard let image else {
            ClipnoirPalette.line.nsColor.setFill()
            NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
            return
        }
        let scale = min(bounds.width / CGFloat(image.width), bounds.height / CGFloat(image.height))
        let width = CGFloat(image.width) * scale
        let height = CGFloat(image.height) * scale
        let rect = NSRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height)
        let pictureRadius = min(radius, min(width, height) / 2)
        let outline = NSBezierPath(roundedRect: rect, xRadius: pictureRadius, yRadius: pictureRadius)
        NSGraphicsContext.saveGraphicsState()
        outline.addClip()
        NSGraphicsContext.current?.cgContext.draw(image, in: rect)

        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        (dark ? NSColor.white : NSColor.black).withAlphaComponent(0.12).setStroke()
        // Clipping the stroke to the picture leaves a 1 pt inside edge.
        outline.lineWidth = 2
        outline.stroke()
        NSGraphicsContext.restoreGraphicsState()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}

/// TextKit lays out both the highlight and the displayed glyphs, including Thai
/// clusters and truncation. Only the exact display-string match is highlighted.
@MainActor
final class MatchLabel: NSView {
    private struct LineLayout {
        let storage: NSTextStorage
        let manager: NSLayoutManager
        let container: NSTextContainer
        let match: NSRange?
    }
    private var lineLayout: LineLayout?
    var value = "" {
        didSet {
            guard value != oldValue else { return }
            setAccessibilityLabel(value)
            invalidateLineLayout()
        }
    }
    var query = "" { didSet { if query != oldValue { invalidateLineLayout() } } }
    var monospaced = false { didSet { if monospaced != oldValue { invalidateLineLayout() } } }
    var selected = false {
        didSet {
            guard selected != oldValue else { return }
            if let storage = lineLayout?.storage {
                storage.addAttribute(.foregroundColor, value: ink, range: NSRange(location: 0, length: storage.length))
            }
            needsDisplay = true
        }
    }
    private var ink: NSColor { selected ? .alternateSelectedControlTextColor : .labelColor }
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { nil }
    private func invalidateLineLayout() {
        lineLayout = nil
        needsDisplay = true
    }
    private func makeLineLayout() -> LineLayout {
        let code = monospaced || PanelPolicy.isCodeLike(value)
        let font: NSFont = code ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 13)
        let paragraph = NSMutableParagraphStyle()
        // The view provides 24 pt clearance; centre the natural glyph line within it.
        paragraph.lineBreakMode = .byTruncatingTail
        let storage = NSTextStorage(string: value, attributes: [.font: font, .paragraphStyle: paragraph, .foregroundColor: ink])
        var match: NSRange?
        if !query.isEmpty, let range = value.range(of: query, options: .caseInsensitive) {
            match = NSRange(range, in: value)
            storage.addAttributes([.font: code ? NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold) : NSFont.systemFont(ofSize: 13, weight: .semibold),
                                   .underlineStyle: NSUnderlineStyle.single.rawValue], range: match!)
        }
        let manager = NSLayoutManager()
        let container = NSTextContainer(size: bounds.size)
        container.lineFragmentPadding = 0; container.maximumNumberOfLines = 1; container.lineBreakMode = .byTruncatingTail
        manager.addTextContainer(container); storage.addLayoutManager(manager)
        return LineLayout(storage: storage, manager: manager, container: container, match: match)
    }
    override func draw(_ dirtyRect: NSRect) {
        let line = lineLayout ?? makeLineLayout()
        lineLayout = line
        let layout = line.manager
        let container = line.container
        if container.size != bounds.size { container.size = bounds.size }
        let glyphs = layout.glyphRange(for: container)
        let used = layout.usedRect(for: container)
        let origin = NSPoint(x: 0, y: (bounds.height - used.height) / 2 - used.minY)
        if let match = line.match {
            let matchedGlyphs = layout.glyphRange(forCharacterRange: match, actualCharacterRange: nil)
            let truncated = glyphs.length > 0 ? layout.truncatedGlyphRange(inLineFragmentForGlyphAt: glyphs.location) : NSRange(location: NSNotFound, length: 0)
            // Do not mark an ellipsis as though it were matching content.
            if truncated.location == NSNotFound || NSIntersectionRange(matchedGlyphs, truncated).length == 0 {
                (selected ? NSColor.shadowColor.withAlphaComponent(0.2) : .separatorColor).setFill()
                layout.enumerateEnclosingRects(forGlyphRange: NSIntersectionRange(matchedGlyphs, glyphs), withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: container) { rect, _ in
                    NSBezierPath(roundedRect: rect.offsetBy(dx: origin.x, dy: origin.y), xRadius: 2, yRadius: 2).fill()
                }
            }
        }
        layout.drawGlyphs(forGlyphRange: glyphs, at: origin)
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        invalidateLineLayout()
    }
}

@MainActor
final class HistorySelectionRow: NSTableRowView {
    var showMenu: (() -> Bool)?
    override func accessibilityPerformShowMenu() -> Bool { showMenu?() ?? false }

    // Search keeps keyboard focus; the chosen item still uses native accent selection.
    override var isEmphasized: Bool { get { true } set {} }
    override var isSelected: Bool { didSet { if isSelected != oldValue { syncSelection() } } }
    override func didAddSubview(_ subview: NSView) { super.didAddSubview(subview); syncSelection() }
    private func syncSelection() {
        for case let cell as HistoryRow in subviews { cell.applySelection(isSelected) }
        needsDisplay = true
    }
    override func drawSelection(in dirtyRect: NSRect) {
        guard isSelected else { return }
        NSColor.controlAccentColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill()
    }
}

@MainActor
final class HistorySectionRow: NSTableRowView {
    override func drawBackground(in dirtyRect: NSRect) {}
    override func drawSeparator(in dirtyRect: NSRect) {}
}

@MainActor
final class HistoryLabelEditor: NSTextField {
    override class var cellClass: AnyClass? {
        get { CenteredLabelCell.self }
        set {}
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        isBordered = false
        isBezeled = false
        drawsBackground = false
        textColor = .labelColor
        focusRingType = .exterior
        cell?.backgroundStyle = .normal
    }
    required init?(coder: NSCoder) { nil }
    private var backgroundShape: NSBezierPath {
        NSBezierPath(roundedRect: bounds, xRadius: 4, yRadius: 4)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.textBackgroundColor.setFill()
        backgroundShape.fill()
        super.draw(dirtyRect)
    }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() {
        NSColor.black.setFill()
        backgroundShape.fill()
    }
}

@MainActor
final class CenteredLabelCell: NSTextFieldCell {
    var isAccessibilityHeading = false
    var spokenValue: (() -> String?)?

    // AppKit exposes the text field's cell in the accessibility tree.
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .value, let value = MainActor.assumeIsolated({ spokenValue?() }) { return value }
        if MainActor.assumeIsolated({ isAccessibilityHeading }) {
            switch attribute {
            case .role: return NSAccessibility.Role.headingRole.rawValue
            case .roleDescription: return NSAccessibility.Role.headingRole.description(with: nil)
            default: break
            }
        }
        return super.accessibilityAttributeValue(attribute)
    }

    override func drawingRect(forBounds rect: NSRect) -> NSRect {
        var result = super.drawingRect(forBounds: rect)
        let height = min(result.height, super.cellSize(forBounds: rect).height)
        result.origin.y += (result.height - height) / 2
        result.size.height = height
        return result
    }
}

@MainActor
final class CenteredLabel: NSTextField {
    override class var cellClass: AnyClass? {
        get { CenteredLabelCell.self }
        set {}
    }
}

@MainActor
final class PanelBaseView: NSView {
    override init(frame: NSRect) {
        super.init(frame: frame)
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.intersection(dirtyRect).fill()
    }
    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
