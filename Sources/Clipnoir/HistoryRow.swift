import AppKit
import ClipnoirCore

@MainActor
final class HistoryRow: NSTableCellView {
    let contentLabel = MatchLabel()
    let timeLabel = CenteredLabel(labelWithString: "")
    let appIconView = NSImageView()
    var sourceIcon: NSImage? {
        didSet { applySelection(contentLabel.selected) }
    }
    override init(frame: NSRect) {
        super.init(frame: frame)
        for view in [appIconView, contentLabel, timeLabel] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        timeLabel.font = .systemFont(ofSize: 11)
        timeLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        timeLabel.setContentHuggingPriority(.required, for: .horizontal)
        NSLayoutConstraint.activate([
            appIconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            appIconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            appIconView.widthAnchor.constraint(equalToConstant: 16),
            appIconView.heightAnchor.constraint(equalToConstant: 16),
            contentLabel.leadingAnchor.constraint(equalTo: appIconView.trailingAnchor, constant: 8),
            contentLabel.trailingAnchor.constraint(equalTo: timeLabel.leadingAnchor, constant: -8),
            contentLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            contentLabel.heightAnchor.constraint(equalToConstant: 28),
            timeLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            timeLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            timeLabel.heightAnchor.constraint(equalToConstant: 28)
        ])
    }
    required init?(coder: NSCoder) { nil }
    func applySelection(_ selected: Bool) {
        contentLabel.selected = selected
        timeLabel.textColor = selected ? .alternateSelectedControlTextColor : .secondaryLabelColor
        // Source app artwork stays full colour even on the emphasized row.
        appIconView.image = sourceIcon
        (appIconView.cell as? NSImageCell)?.backgroundStyle = .normal
    }
    override var backgroundStyle: NSView.BackgroundStyle {
        didSet { applySelection(backgroundStyle == .emphasized) }
    }
}

/// TextKit lays out both the highlight and the displayed glyphs, including Thai
/// clusters and truncation. Only the exact display-string match is highlighted.
@MainActor
final class MatchLabel: NSView {
    var value = "" { didSet { needsDisplay = true; setAccessibilityLabel(value) } }
    var query = "" { didSet { needsDisplay = true } }
    var selected = false { didSet { needsDisplay = true } }
    override var isFlipped: Bool { true }
    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true); setAccessibilityRole(.staticText)
    }
    required init?(coder: NSCoder) { nil }
    override func draw(_ dirtyRect: NSRect) {
        let code = PanelPolicy.isCodeLike(value)
        let font: NSFont = code ? .monospacedSystemFont(ofSize: 12, weight: .regular) : .systemFont(ofSize: 13)
        let paragraph = NSMutableParagraphStyle()
        // The view provides 28 pt clearance; centre the natural glyph line within it.
        paragraph.lineBreakMode = .byTruncatingTail
        let storage = NSTextStorage(string: value, attributes: [.font: font, .paragraphStyle: paragraph,
            .foregroundColor: selected ? NSColor.alternateSelectedControlTextColor : NSColor.labelColor])
        var match: NSRange?
        if !query.isEmpty, let range = value.range(of: query, options: .caseInsensitive) {
            match = NSRange(range, in: value)
            storage.addAttributes([.font: code ? NSFont.monospacedSystemFont(ofSize: 12, weight: .semibold) : NSFont.systemFont(ofSize: 13, weight: .semibold),
                                   .underlineStyle: NSUnderlineStyle.single.rawValue], range: match!)
        }
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: bounds.size)
        container.lineFragmentPadding = 0; container.maximumNumberOfLines = 1; container.lineBreakMode = .byTruncatingTail
        layout.addTextContainer(container); storage.addLayoutManager(layout)
        let glyphs = layout.glyphRange(for: container)
        let used = layout.usedRect(for: container)
        let origin = NSPoint(x: 0, y: (bounds.height - used.height) / 2 - used.minY)
        if let match {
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
}

@MainActor
final class HistorySelectionRow: NSTableRowView {
    // Search keeps keyboard focus; the chosen item still uses native accent selection.
    override var isEmphasized: Bool { get { true } set {} }
    override var isSelected: Bool { didSet { syncSelection() } }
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
