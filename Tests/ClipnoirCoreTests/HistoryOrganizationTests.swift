import Foundation
import Testing
@testable import ClipnoirCore

private func expectOrder(_ index: HistoryIndex, pins: [ItemID], history: [ItemID],
                         sourceLocation: SourceLocation = #_sourceLocation) {
    let results = index.results()
    expectSafe(results.pinned.map(\.id) == pins, sourceLocation: sourceLocation)
    expectSafe(results.pinned.map(\.pinOrder) == pins.indices.map(Optional.some), sourceLocation: sourceLocation)
    expectSafe(results.history.map(\.id) == history, sourceLocation: sourceLocation)
    expectSafe(results.history.allSatisfy { $0.pinOrder == nil }, sourceLocation: sourceLocation)
    expectSafe(results.orderedItems.map(\.id) == pins + history, sourceLocation: sourceLocation)
}

@Test func pinUnpinDeleteAndReorderKeepStoreAndIndexInSync() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let first = try await store.add(item("first"), now: date(1)).entry.id
    let second = try await store.add(item("second"), now: date(2)).entry.id
    let third = try await store.add(item("third"), now: date(3)).entry.id
    let other = try await store.add(item("other"), now: date(4)).entry.id
    var index = HistoryIndex(entries: try await store.loadIndex().entries)
    expectOrder(index, pins: [], history: [other, third, second, first])

    index.update(try await store.setPinned(first, true))
    expectOrder(index, pins: [first], history: [other, third, second])
    index.update(try await store.setLabel(second, label: "Fixture label"))
    index.update(try await store.setPinned(third, true))
    index.update(try await store.setPinned(first, true))
    expectOrder(index, pins: [first, second, third], history: [other])

    index.update(try await store.movePin(third, to: 0))
    expectOrder(index, pins: [third, first, second], history: [other])
    index.update(try await store.movePin(third, to: 2))
    expectOrder(index, pins: [first, second, third], history: [other])
    await #expect(throws: HistoryStoreError.invalidPinMove) { _ = try await store.movePin(first, to: -1) }
    await #expect(throws: HistoryStoreError.invalidPinMove) { _ = try await store.movePin(third, to: 3) }
    await #expect(throws: HistoryStoreError.invalidPinMove) { _ = try await store.movePin(other, to: 1) }
    expectOrder(HistoryIndex(entries: try await store.loadIndex().entries), pins: [first, second, third], history: [other])

    let unpinned = try await store.setPinned(second, false)
    expectSafe(unpinned.label == "Fixture label")
    expectSafe(unpinned.lastUsedAt == date(2))
    index.update(unpinned)
    expectOrder(index, pins: [first, third], history: [other, second])
    expectSafe(index.results(query: "fixture").history.first?.id == second)
    index.update(try await store.setPinned(second, true))
    expectOrder(index, pins: [first, third, second], history: [other])
    try await store.delete(third)
    index.remove([third])
    expectOrder(index, pins: [first, second], history: [other])
    try await store.close()

    let reopened = try fixture.open()
    let persisted = HistoryIndex(entries: try await reopened.loadIndex().entries)
    expectOrder(persisted, pins: [first, second], history: [other])
    expectSafe(persisted.results(query: "fixture").pinned.first?.id == second)
    try await reopened.close()
}

@Test func labelsNormalizeAndReplaceSearchKeys() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    var input = item("clipboard fixture")
    input.searchText = "search tail"
    let added = try await store.add(input, now: date(1))
    let id = added.entry.id
    var index = HistoryIndex(entries: [added.entry])
    let empty = try await store.setLabel(id, label: " \n\t")
    expectSafe(!empty.isPinned && empty.label == nil)
    let thaiLabel = "ที่ประชุม"
    let cluster = "👩🏽‍💻"
    let longLabel = "\(thaiLabel) English " + String(repeating: cluster, count: 100)
    let labelled = try await store.setLabel(id, label: " \n\t\(thaiLabel)\r\nEnglish\u{2028}" + String(repeating: cluster, count: 100) + " \n")
    expectSafe(labelled.label == String(longLabel.prefix(100)))
    expectSafe(labelled.label?.count == 100)
    expectSafe(labelled.isPinned)
    index.update(labelled)
    expectOrder(index, pins: [id], history: [])
    for query in ["ที", "ENGLISH", "search tail"] {
        expectSafe(index.results(query: query).pinned.map(\.id) == [id])
    }

    let trimmed = try await store.setLabel(id, label: " \n\t New name \t\n ")
    expectSafe(trimmed.label == "New name")
    index.update(trimmed)
    expectSafe(index.results(query: "new name").pinned.map(\.id) == [id])
    expectSafe(index.results(query: "ที").orderedItems.isEmpty)
    let removed = try await store.setLabel(id, label: " \n\t")
    expectSafe(removed.label == nil)
    index.update(removed)
    expectOrder(index, pins: [id], history: [])
    expectSafe(index.results(query: "new name").orderedItems.isEmpty)
    expectSafe(index.results(query: "search tail").pinned.map(\.id) == [id])

    let absent = try await store.setLabel(id, label: nil)
    expectSafe(absent == removed)
    try await store.close()
}

@Test func pinByteLimitRejectsPinAndLabelAtomically() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let original = try fixture.open(limits: StoreLimits(maxTotalBytes: 8))
    let first = try await original.add(item("1111"), now: date(1)).entry.id
    let second = try await original.add(item("2222"), now: date(2)).entry.id
    _ = try await original.setPinned(first, true)
    _ = try await original.setLabel(second, label: "Previous label")
    _ = try await original.setPinned(second, false)
    try await original.close()
    let store = try fixture.open(limits: StoreLimits(maxTotalBytes: 7))
    let before = try await store.loadIndex().entries
    await #expect(throws: HistoryStoreError.pinLimit) { _ = try await store.setPinned(second, true) }
    await #expect(throws: HistoryStoreError.pinLimit) { _ = try await store.setLabel(second, label: "Rejected label") }
    expectSafe(try await store.loadIndex().entries == before)
    expectOrder(HistoryIndex(entries: before), pins: [first], history: [second])
    try await store.setLimits(StoreLimits(maxTotalBytes: 8))
    expectSafe(try await store.setPinned(second, true).pinOrder == 1)
    try await store.close()
}

@Test func dedupingAPinKeepsItsLabelAndPosition() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let earlier = try await store.add(item("04"), now: date(1)).entry.id
    let input = item("17")
    let later = try await store.add(input, now: date(2)).entry.id
    _ = try await store.setPinned(earlier, true)
    let labelled = try await store.setLabel(later, label: "Team number")
    var index = HistoryIndex(entries: try await store.loadIndex().entries)

    let duplicate = try await store.add(input, now: date(8))
    index.apply(duplicate)
    expectSafe(duplicate.prunedIDs.isEmpty)
    expectSafe(duplicate.entry.id == later)
    expectSafe(duplicate.entry.isPinned)
    expectSafe(duplicate.entry.pinOrder == labelled.pinOrder)
    expectSafe(duplicate.entry.label == labelled.label)
    expectSafe(duplicate.entry.lastUsedAt == date(8))
    expectOrder(index, pins: [earlier, later], history: [])
    expectSafe(try await store.stats().itemCount == 2)
    try await store.close()
}

@Test func clearRemovesUnpinnedRowsAndBlobsAndPreservesPins() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let pinnedItem = item("pinned fixture", kind: .image)
    let pin = try await store.add(pinnedItem, now: date(1)).entry.id
    _ = try await store.setLabel(pin, label: "Keep")
    let pinnedBlobs = try fixture.blobs()
    expectSafe(pinnedBlobs.count == 1)
    let image = try await store.add(item("image fixture", kind: .image), now: date(2)).entry.id
    let text = try await store.add(item("text fixture"), now: date(3)).entry.id
    _ = try await store.setLabel(text, label: "Remove")
    _ = try await store.setPinned(text, false)
    var index = HistoryIndex(entries: try await store.loadIndex().entries)
    expectSafe(try fixture.blobs().count == 2)
    expectSafe(index.hasUnpinnedItems)

    let removed = try await store.clearUnpinned()
    expectSafe(Set(removed) == Set([image, text]))
    index.remove(removed)
    expectOrder(index, pins: [pin], history: [])
    expectSafe(!index.hasUnpinnedItems)
    expectOrder(HistoryIndex(entries: try await store.loadIndex().entries), pins: [pin], history: [])
    expectSafe(try fixture.blobs() == pinnedBlobs)
    expectSafe(sameContent(try await store.content(of: pin), pinnedItem.representations))
    await #expect(throws: HistoryStoreError.itemNotFound) { _ = try await store.content(of: image) }
    await #expect(throws: HistoryStoreError.itemNotFound) { _ = try await store.content(of: text) }
    expectSafe(try await store.clearUnpinned().isEmpty)
    try await store.close()
}
