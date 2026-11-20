import Foundation
import Testing
@testable import ClipnoirCore

@Test func pastePlansForEveryKindAndMode() throws {
    let plain = Representation(type: CapturePolicy.plainType, data: Data("Synthetic text".utf8))
    let rich = Representation(type: "public.rtf", data: Data("Synthetic rich text".utf8))
    let png = Representation(type: "public.png", data: Data([1, 2, 3]))
    let urls = [URL(fileURLWithPath: "/tmp/test one"), URL(fileURLWithPath: "/tmp/ไทย")]
    let files = Representation(type: CapturePolicy.fileType, data: Data(urls.map(\.absoluteString).joined(separator: "\n").utf8))
    for mode in [PastePlan.Mode.normal, .plainText] {
        let text = try PastePlan(kind: .text, representations: [plain, rich], mode: mode)
        expectSafe(text.items.count == 1)
        expectSafe(sameContent(Array(text.items[0].dropLast()), mode == .normal ? [plain, rich] : [plain]))
        let image = try PastePlan(kind: .image, representations: [png], mode: mode)
        expectSafe(image.items.count == 1 && sameContent(Array(image.items[0].dropLast()), [png]))
        let file = try PastePlan(kind: .file, representations: [files], mode: mode)
        expectSafe(file.items.count == (mode == .normal ? 2 : 1))
        if mode == .normal {
            expectSafe(file.items.enumerated().allSatisfy { n, reps in reps[0].type == "public.file-url" && reps[0].data == Data(urls[n].absoluteString.utf8) })
        } else {
            expectSafe(file.items[0][0].type == CapturePolicy.plainType && file.items[0][0].data == Data(urls.map(\.path).joined(separator: "\n").utf8))
        }
        for plan in [text, image, file] {
            expectSafe(plan.items[0].last?.type == CaptureMarkers.origin)
            expectSafe(plan.items.flatMap { $0 }.filter { $0.type == CaptureMarkers.origin }.count == 1)
        }
    }
    expectSafe(try PastePlan.fileURLs(files.data) == urls)
}
@Test func invalidPasteContentIsRejected() {
    for kind in [ClipKind.text, .image, .file] {
        do { _ = try PastePlan(kind: kind, representations: [], mode: .normal); Issue.record("Expected missing representation") }
        catch {}
    }
    for text in ["", "https://example.invalid", "file:///tmp/valid\ninvalid", "file:///tmp/valid\n"] {
        do { _ = try PastePlan.fileURLs(Data(text.utf8)); Issue.record("Expected invalid files") }
        catch {}
    }
}
@Test func codeLikeContent() {
    for text in ["https://example.invalid", "custom+scheme://value", "SELECT * FROM table", "insert into t", "UPDATE t", "DELETE FROM t", "WITH t AS ()"] {
        expectSafe(PanelPolicy.isCodeLike(text))
    }
    for text in ["Meeting note", "SELECTED item", "WITHIN", "https:example", "ไทย", "a note with https://example.invalid"] {
        expectSafe(!PanelPolicy.isCodeLike(text))
    }
}

@Test func authenticationFocusOnlyTreatsADifferentRegularAppAsMovingOn() {
    let policy = PanelAuthenticationFocus(previousApp: 100, clipnoirApp: 200)
    let cases: [(pid: Int32?, regular: Bool, systemPrompt: Bool, front: PanelAuthenticationFocus.Front)] = [
        (100, true, false, .same),
        (100, false, false, .same),
        (100, true, true, .system),
        (200, false, false, .clipnoir),
        (300, true, false, .other),
        (300, false, false, .system),
        (300, true, true, .system),
        (nil, false, false, .system)
    ]
    for fixture in cases {
        let front = policy.classify(afterApp: fixture.pid, isRegular: fixture.regular, isSystemPrompt: fixture.systemPrompt)
        #expect(front == fixture.front)
        #expect(PanelAuthenticationFocus.disposition(front: front, closedDuringPrompt: false) == (front == .other ? .closed : .kept))
        #expect(PanelAuthenticationFocus.disposition(front: front, closedDuringPrompt: true) == .closed)
    }
    let unknown = PanelAuthenticationFocus(previousApp: nil, clipnoirApp: 200)
    #expect(unknown.classify(afterApp: 300, isRegular: true) == .other)
}

@Test func authenticationSettlingWaitsAgainWhenThePreviousAppTakesKeyLate() {
    var settling = PanelAuthenticationFocus.Settling()
    let samples: [(PanelAuthenticationFocus.Front, Bool, Int, Bool)] = [
        (.system, false, 0, false),
        (.same, true, 25, false),
        (.same, false, 150, false),
        (.same, true, 175, false),
        (.same, true, 324, false),
        (.same, true, 325, true)
    ]
    for (front, isKey, milliseconds, expected) in samples {
        let settled = settling.isSettled(front: front, isKey: isKey, elapsed: .milliseconds(milliseconds))
        #expect(settled == expected)
    }
}

@Test func authenticationSettlingIsBoundedEvenIfThePromptAgentIsStillFrontmost() {
    var settling = PanelAuthenticationFocus.Settling()
    expectSafe(!settling.isSettled(front: .system, isKey: false, elapsed: .milliseconds(499)))
    expectSafe(settling.isSettled(front: .system, isKey: false, elapsed: .milliseconds(500)))
    expectSafe(settling.isSettled(front: .other, isKey: false, elapsed: .zero))
}

@Test func authenticationSettlingDoesNotAssumeAnUnchangedFrontmostAppMeansTheSystemPromptIsGone() {
    var settling = PanelAuthenticationFocus.Settling()
    expectSafe(!settling.isSettled(front: .same, isKey: true, elapsed: .zero))
    expectSafe(!settling.isSettled(front: .same, isKey: true, elapsed: .milliseconds(499)))
    expectSafe(settling.isSettled(front: .same, isKey: true, elapsed: .milliseconds(500)))
}

@Test func relativeTimeBoundaries() {
    let now = date(1_000_000)
    for (seconds, expected) in [(0.0, RelativeTime.now), (59, .now), (60, .minutes(1)), (3599, .minutes(59)),
                               (3600, .hours(1)), (86399, .hours(23)), (86400, .days(1)), (604799, .days(6))] {
        expectSafe(RelativeTime(now.addingTimeInterval(-seconds), now: now) == expected)
    }
    let old = now.addingTimeInterval(-604800)
    expectSafe(RelativeTime(old, now: now) == .date(old))
    expectSafe(RelativeTime(now.addingTimeInterval(60), now: now) == .now)
}
@Test func commandNumberOrderIsPinnedFirst() {
    let entries = (0..<12).map { n in
        IndexEntry(id: UUID(), kind: .text, createdAt: date(Double(n)), lastUsedAt: date(Double(n)),
            isPinned: n < 2, pinOrder: n < 2 ? 1 - n : nil, byteSize: 0, charCount: 0, preview: "", searchText: "")
    }
    let ordered = HistoryIndex(entries: entries).results().orderedItems
    expectSafe(ordered.prefix(2).map(\.id) == [entries[1].id, entries[0].id])
    expectSafe(ordered[2].id == entries[11].id && ordered[8].id == entries[5].id)
}

@Test func panelSizeUnitUsesShortBytesBelowDecimalKilobyte() {
    for count: Int64 in [0, 1, 25, 126, 999] { expectSafe(PanelSizeUnit(byteCount: count) == .bytes) }
    for count: Int64 in [1_000, 1_024, 1_000_000, Int64.max] {
        expectSafe(PanelSizeUnit(byteCount: count) == .formattedFileSize)
    }
}

@Test func secretPastePlansAddConcealmentAlongsideOrigin() throws {
    let inputs: [(ClipKind, Representation)] = [
        (.text, Representation(type: CapturePolicy.plainType, data: Data("DEMO-ONLY".utf8))),
        (.image, Representation(type: "public.png", data: Data([1, 2, 3]))),
        (.file, Representation(type: CapturePolicy.fileType, data: Data("file:///tmp/demo-a\nfile:///tmp/demo-b".utf8)))
    ]
    for (kind, representation) in inputs {
        for mode in [PastePlan.Mode.normal, .plainText] {
            let secret = try PastePlan(kind: kind, representations: [representation], mode: mode, isSecret: true)
            expectSafe(secret.isSecret)
            expectSafe(secret.items[0].suffix(2).map(\.type) == [CaptureMarkers.origin, CaptureMarkers.concealedType])
            expectSafe(secret.items.dropFirst().flatMap { $0 }.allSatisfy { !CaptureMarkers.all.contains($0.type) })
            let ordinary = try PastePlan(kind: kind, representations: [representation], mode: mode)
            expectSafe(!ordinary.isSecret)
            expectSafe(ordinary.items[0].last?.type == CaptureMarkers.origin)
            expectSafe(ordinary.items.flatMap { $0 }.allSatisfy { !CaptureMarkers.concealed.contains($0.type) })
        }
    }
}
