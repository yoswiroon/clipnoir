import AppKit
import ClipnoirCore

@MainActor
final class HistoryRow: NSTableCellView {
    let contentLabel = MatchLabel()
    let timeLabel = CenteredLabel(labelWithString: "")
    let appIconView = NSImageView()
    private var rowLabel: CenteredLabel?
    private var labelLayoutGuide: NSLayoutGuide?
    private var withoutLabel: NSLayoutConstraint!
    private var afterLabel: NSLayoutConstraint?
    var sourceIcon: NSImage? {
        didSet {
            if oldValue !== sourceIcon { appIconView.image = sourceIcon }
        }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [appIconView, contentLabel, timeLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        withoutLabel = contentLabel.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8)
        timeLabel.font = .systemFont(ofSize: 11)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            appIconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            appIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            appIconView.widthAnchor.constraint(equalToConstant: 16),
            appIconView.heightAnchor.constraint(equalToConstant: 16),
            withoutLabel,
            contentLabel.trailingAnchor.constraint(equalTo: timeLabel.leadingAnchor, constant: -8),
            contentLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            contentLabel.heightAnchor.constraint(equalToConstant: 28),
            timeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            timeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            timeLabel.heightAnchor.constraint(equalToConstant: 28)
        ])
    }
    required init?(coder: NSCoder) { nil }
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
            contentArea.trailingAnchor.constraint(equalTo: contentLabel.trailingAnchor),
            contentArea.topAnchor.constraint(equalTo: contentLabel.topAnchor),
            contentArea.bottomAnchor.constraint(equalTo: contentLabel.bottomAnchor),
            view.leadingAnchor.constraint(equalTo: contentArea.leadingAnchor),
            view.topAnchor.constraint(equalTo: contentArea.topAnchor),
            view.bottomAnchor.constraint(equalTo: contentArea.bottomAnchor),
            view.widthAnchor.constraint(lessThanOrEqualTo: contentArea.widthAnchor, multiplier: 0.55)
        ])
        withoutLabel.isActive = false
        afterLabel = contentLabel.leadingAnchor.constraint(equalTo: view.trailingAnchor, constant: 8)
        afterLabel?.isActive = true
        rowLabel = view
        return view
    }
    func showEditor(_ editor: NSTextField) {
        rowLabel?.isHidden = true
        contentLabel.isHidden = true
        editor.translatesAutoresizingMaskIntoConstraints = false
        addSubview(editor)
        NSLayoutConstraint.activate([
            editor.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8),
            editor.trailingAnchor.constraint(equalTo: contentLabel.trailingAnchor),
            editor.topAnchor.constraint(equalTo: contentLabel.topAnchor),
            editor.bottomAnchor.constraint(equalTo: contentLabel.bottomAnchor)
        ])
        layoutSubtreeIfNeeded()
    }
    func hideEditor(_ editor: NSTextField) {
        editor.removeFromSuperview()
        rowLabel?.isHidden = false
        contentLabel.isHidden = false
    }
    override var draggingImageComponents: [NSDraggingImageComponent] {
        // Drag images can leave the protected window. Only show a generic glyph.
        let component = NSDraggingImageComponent(key: .icon)
        component.contents = NSImage(systemSymbolName: "pin", accessibilityDescription: nil)
        component.frame = NSRect(x: 8, y: 8, width: 16, height: 16)
        return [component]
    }
    func applySelection(_ selected: Bool) {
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
        let code = PanelPolicy.isCodeLike(value)
        let font: NSFont = code ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 13)
        let paragraph = NSMutableParagraphStyle()
        // The view provides 28 pt clearance; centre the natural glyph line within it.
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
