import Foundation
import Testing
@testable import ClipnoirCore

@Test(arguments: [RowAccessibilityText.SecretMask.text(characters: 21), .image, .files(count: 2), .files(count: nil)])
func rowAccessibilityAnnouncesOnlyPermittedContent(mask: RowAccessibilityText.SecretMask) {
    let states = [false, true]
    for secret in states {
        for revealed in states {
            for shareMode in states {
                for pinned in states {
                    checkRowLabel(mask: mask, secret: secret, revealed: revealed, shareMode: shareMode, pinned: pinned)
                }
            }
        }
    }
}

private func checkRowLabel(mask: RowAccessibilityText.SecretMask, secret: Bool, revealed: Bool, shareMode: Bool, pinned: Bool) {
    let (kind, charCount, fileCount, maskedDescription): (ClipKind, Int, Int?, String) = switch mask {
    case .text(let count): (.text, count, nil, "Secret, \(count) characters")
    case .image: (.image, 0, nil, "Secret, image")
    case .files(let count?): (.file, 0, count, "Secret, \(count) files")
    case .files(nil): (.file, 0, nil, "Secret, files")
    }
    let sentinel = "synthetic protected content"
    let content = kind == .text ? sentinel + "\nsecond line" : sentinel
    let date = Date(timeIntervalSince1970: 0)
    let entry = IndexEntry(id: ItemID(), kind: kind, createdAt: date, lastUsedAt: date, isPinned: pinned,
                           isSecret: secret, byteSize: 0, charCount: charCount, label: "Label", preview: "", searchText: "",
                           fileCount: fileCount)
    var contentReads = 0
    var masks: [RowAccessibilityText.SecretMask] = []
    func readContent() -> String {
        contentReads += 1
        return content
    }
    let spoken = RowAccessibilityText.label(for: entry, pinIndex: pinned ? 3 : nil, isRevealed: revealed, shareMode: shareMode,
        relativeTime: "Yesterday", appName: "App", content: readContent(), kindName: { $0.rawValue },
        secretText: { resolvedMask in
            masks.append(resolvedMask)
            return maskedDescription
        }, pinText: { $0.map { "Pinned, ⌘\($0)" } ?? "Pinned" })

    let allowsContent = !shareMode && (!secret || revealed)
    expectSafe(spoken.contains(sentinel) == allowsContent)
    #expect(contentReads == (allowsContent ? 1 : 0))
    #expect(masks == (!shareMode && secret && !revealed ? [mask] : []))
    if shareMode {
        expectSafe(spoken == "\(kind.rawValue), Label, App, Yesterday")
    } else {
        let spokenContent = allowsContent ? sentinel : maskedDescription
        let pin = pinned ? ", Pinned, ⌘3" : ""
        expectSafe(spoken == "Label, \(spokenContent), App, Yesterday\(pin)")
    }
}

@Test func indexKeepsOnlyThePublicFirstLineForAccessibility() {
    let date = Date(timeIntervalSince1970: 0)
    var entry = IndexEntry(id: ItemID(), kind: .text, createdAt: date, lastUsedAt: date, byteSize: 0,
                           charCount: 21, preview: "example first second", searchText: "example first\nsecond")
    var index = HistoryIndex(entries: [entry])
    expectSafe(index.accessibilityFirstLine(for: entry.id) == "example first")
    entry.isSecret = true
    index.update(entry)
    expectSafe(index.accessibilityFirstLine(for: entry.id) == nil)
}
