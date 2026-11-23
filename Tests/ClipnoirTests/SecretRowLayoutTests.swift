import AppKit
import ClipnoirCore
import Testing
@testable import Clipnoir

@Test(arguments: [CGFloat(24), CGFloat(28)])
@MainActor func inlineFrostFitsBetweenTheLabelAndTime(rowHeight: CGFloat) throws {
    let row = HistoryRow(frame: NSRect(x: 0, y: 0, width: 288, height: rowHeight))
    let tableArea = NSView(frame: row.frame)
    row.translatesAutoresizingMaskIntoConstraints = false
    tableArea.addSubview(row)
    NSLayoutConstraint.activate([
        row.leadingAnchor.constraint(equalTo: tableArea.leadingAnchor),
        row.bottomAnchor.constraint(equalTo: tableArea.bottomAnchor),
        row.widthAnchor.constraint(equalToConstant: 288),
        row.heightAnchor.constraint(equalToConstant: rowHeight)
    ])
    row.timeLabel.stringValue = "31 min"
    let fixtures: [(ClipKind, String?)] = [
        (.text, "AWS staging"),
        (.text, nil),
        (.image, nil),
        (.file, String(repeating: "Long label ", count: 12)),
        (.text, String(repeating: "Long label ", count: 12))
    ]
    for (kind, label) in fixtures {
        let now = Date()
        let entry = IndexEntry(id: ItemID(), kind: kind, createdAt: now, lastUsedAt: now, isSecret: true,
                               byteSize: 40, charCount: label == nil ? 16 : 40, label: label,
                               preview: "", searchText: "", fileCount: kind == .file ? 2 : nil)
        row.setLabel(label)
        row.showContent(id: entry.id, value: "", query: "", mask: entry.secretMaskLabel)
        row.applySelection(label != nil)
        tableArea.layoutSubtreeIfNeeded()

        let slot = try #require(row.contentLabel.superview)
        let frost = try #require(slot.subviews.compactMap { $0 as? FrostView }.first)
        let box = row.convert(frost.bounds, from: frost)
        let frostHost = try #require(frost.subviews.first)
        #expect(frost.clipsToBounds)
        #expect(frostHost.frame == frost.bounds)
        #expect(box.height == rowHeight - 4)
        #expect(box.midY == row.bounds.midY)
        let time = row.timeLabel.alignmentRect(forFrame: row.timeLabel.frame)
        #expect(box.maxX == time.minX - 8)
        #expect(box.width >= frost.minimumInlineWidth)
        if label != nil {
            let rowLabel = try #require(row.subviews.compactMap { $0 as? CenteredLabel }.first { $0 !== row.timeLabel })
            let labelBox = rowLabel.alignmentRect(forFrame: rowLabel.frame)
            #expect(labelBox.minX == row.appIconView.frame.maxX + 8)
            #expect(box.minX == labelBox.maxX + 8)
            if let label, label.count > 100 {
                #expect(rowLabel.frame.width < rowLabel.intrinsicContentSize.width)
            }
        } else {
            #expect(box.minX == row.appIconView.frame.maxX + 8)
        }
    }
}

@Test @MainActor func revealedRowHairlineFollowsTheRowAndClearsOnRefrost() throws {
    let row = HistoryRow(frame: NSRect(x: 0, y: 0, width: 288, height: 28))
    row.timeLabel.stringValue = "now"
    row.showContent(id: ItemID(), value: "", query: "", mask: "•••• · 9 characters")
    row.applySelection(true)
    row.reveal("DEMO-ONLY", monospaced: true, animated: false,
               deadline: ContinuousClock.now + .seconds(RevealHairline.duration))

    let hairline = try #require(row.subviews.compactMap { $0 as? RevealHairline }.first)
    #expect(hairline.frame == NSRect(x: 3, y: row.isFlipped ? 23 : 3, width: 282, height: 2))
    let layer = try #require(hairline.layer?.sublayers?.first)
    #expect((layer.animation(forKey: "drain") == nil) == NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)

    row.refrost()
    #expect(hairline.superview == nil)
    #expect(row.contentLabel.isHidden)
    let cleared = row.contentLabel.value.isEmpty
    #expect(cleared)
}
