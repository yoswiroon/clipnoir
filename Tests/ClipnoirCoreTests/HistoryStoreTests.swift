import CryptoKit
import Foundation
import Testing
@testable import ClipnoirCore

@Test func keyOpenRulesAndReset() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    expectSafe(f.keys.state.withLock { $0.creates } == 1)
    try await store.close()
    let reopened = try f.open()
    expectSafe(f.keys.state.withLock { $0.creates } == 1)
    try await reopened.close()
    let absent = MemoryKeyProvider()
    #expect(throws: HistoryStoreError.keyMissing) { _ = try HistoryStore.open(directory: f.directory, keys: absent) }
    expectSafe(absent.state.withLock { $0.creates } == 0)
    let wrong = MemoryKeyProvider(key: SymmetricKey(size: .bits256))
    #expect(throws: HistoryStoreError.keyMismatch) { _ = try HistoryStore.open(directory: f.directory, keys: wrong) }
    f.keys.state.withLock { $0.unusable = true }
    #expect(throws: HistoryStoreError.keyUnusable) { _ = try f.open() }
    f.keys.state.withLock { $0.unusable = false }
    let populated = try f.open()
    _ = try await populated.add(item("reset-fixture", kind: .image), now: date(2))
    try await populated.close()
    try f.sql { db in
        try db.transaction { try db.execute("DELETE FROM meta WHERE name = 'key_check'", operation: "test") }
    }
    #expect(throws: HistoryStoreError.keyMissing) { _ = try HistoryStore.open(directory: f.directory, keys: absent) }
    expectSafe(absent.state.withLock { $0.creates } == 0)
    #expect(throws: HistoryStoreError.keyMismatch) { _ = try f.open() }
    // Sidecars may disappear on close; explicitly leave empty fixtures to exercise reset's paths.
    for name in ["clipnoir.sqlite-wal", "clipnoir.sqlite-shm"] {
        _ = FileManager.default.createFile(atPath: f.directory.appendingPathComponent(name).path, contents: Data())
    }
    try HistoryStore.reset(directory: f.directory, keys: f.keys)
    expectSafe(try f.files().isEmpty)
    expectSafe(!FileManager.default.fileExists(atPath: f.directory.appendingPathComponent("blobs").path))
    expectSafe(try f.keys.existingKey() == nil)
    expectSafe(f.keys.state.withLock { $0.deletes } == 1)
    let fresh = try f.open()
    expectSafe(try await fresh.stats().itemCount == 0)
    try await fresh.close()
}

@Test func existingKeyOnEmptyStoreAndUnusableOnFreshStore() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    f.keys.state.withLock { $0.unusable = true }
    #expect(throws: HistoryStoreError.keyUnusable) { _ = try f.open() }
    expectSafe(f.keys.state.withLock { $0.creates } == 0)
    f.keys.state.withLock { $0.unusable = false; $0.key = SymmetricKey(size: .bits256) }
    let store = try f.open()
    expectSafe(f.keys.state.withLock { $0.creates } == 0)
    try await store.close()
}

@Test func crudNormalizationReopeningAndDedupe() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    let cluster = "กิ้"
    var input = item(String(repeating: cluster, count: 4_010))
    input.representations.append(Representation(type: "public.html", data: Data("alternate-fixture".utf8)))
    let first = try await store.add(input, now: date(2))
    expectSafe(first.entry.preview.count == 200)
    expectSafe(first.entry.searchText.count == 4_000)
    let graphemesIntact = first.entry.preview == String(repeating: cluster, count: 200)
    expectSafe(graphemesIntact)
    expectSafe(first.entry.byteSize == input.representations.reduce(0) { $0 + $1.data.count })
    expectSafe(sameContent(try await store.content(of: first.entry.id), input.representations))
    let second = try await store.add(item("second-fixture"), now: date(3))
    input.representations[1] = Representation(type: "public.html", data: Data("replacement-fixture".utf8))
    let moved = try await store.add(input, now: date(4))
    expectSafe(moved.entry.id == first.entry.id)
    expectSafe(moved.entry.lastUsedAt == date(4))
    expectSafe(try await store.stats().itemCount == 2)
    let retained = try await store.content(of: first.entry.id)
    expectSafe(!sameContent(retained, input.representations))
    expectSafe(retained.count == 2)
    let used = try await store.markUsed(second.entry.id, now: date(5))
    expectSafe(used.lastUsedAt == date(5))
    let before = try await store.loadIndex()
    expectSafe(HistoryIndex(entries: before.entries).results().history.first?.id == second.entry.id)
    try await store.close()
    let reopened = try f.open()
    let after = try await reopened.loadIndex()
    let identical = before.entries == after.entries
    expectSafe(identical)
    expectSafe(after.undecryptableCount == 0)
    try await reopened.delete(first.entry.id)
    expectSafe(try await reopened.stats().itemCount == 1)
    await #expect(throws: HistoryStoreError.itemNotFound) { _ = try await reopened.content(of: first.entry.id) }
    try await reopened.close()
    await #expect(throws: HistoryStoreError.closed) { _ = try await reopened.stats() }
}

@Test func blobBoundariesOrphansPermissionsAndDeletion() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    let inline = try await store.add(item(String(repeating: "a", count: 65_536)), now: date(1))
    let blob = try await store.add(item(String(repeating: "b", count: 65_537)), now: date(2))
    let image = try await store.add(item("image-fixture", kind: .image, type: "public.png"), now: date(3))
    expectSafe(try f.blobs().count == 2)
    let storage = try f.sql { db in
        try db.query("SELECT storage, byte_size FROM representations ORDER BY byte_size", operation: "test") {
            (SQLiteDatabase.text($0, 0)!, SQLiteDatabase.int($0, 1))
        }
    }
    expectSafe(storage.map(\.0) == ["blob", "inline", "blob"])
    expectSafe(storage.map(\.1) == [13, 65_536, 65_537])
    for entry in [inline.entry, blob.entry, image.entry] {
        expectSafe(try await store.content(of: entry.id).count == 1)
    }
    for file in try f.files() {
        let mode = try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as! NSNumber
        expectSafe(mode.intValue == 0o600)
    }
    for dir in [f.directory, f.directory.appendingPathComponent("blobs")] {
        let mode = try FileManager.default.attributesOfItem(atPath: dir.path)[.posixPermissions] as! NSNumber
        expectSafe(mode.intValue == 0o700)
    }
    try await store.close()
    let orphan = f.directory.appendingPathComponent("blobs/orphan-fixture")
    try Data([1, 2, 3]).write(to: orphan)
    let reopened = try f.open()
    expectSafe(!FileManager.default.fileExists(atPath: orphan.path))
    expectSafe(try f.blobs().count == 2)
    expectSafe(try await reopened.content(of: blob.entry.id).first?.data.count == 65_537)
    try await reopened.delete(blob.entry.id)
    try await reopened.delete(image.entry.id)
    expectSafe(try f.blobs().isEmpty)
    try await reopened.close()
}

@Test func pruningLRUCountBytesAndPins() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open(limits: StoreLimits(maxUnpinnedItems: 2, maxTotalBytes: 100))
    let pinned = try await store.add(item("pin", kind: .image), now: date(0))
    try f.sql { db in
        try db.transaction { try db.execute("UPDATE items SET is_pinned = 1, pin_order = 0 WHERE id = ?", [.text(pinned.entry.id.uuidString.lowercased())], operation: "test") }
    }
    let first = try await store.add(item("first", created: 1), now: date(1))
    let second = try await store.add(item("second", created: 2), now: date(1))
    let third = try await store.add(item("third"), now: date(3))
    expectSafe(third.prunedIDs == [first.entry.id])
    _ = try await store.markUsed(second.entry.id, now: date(4))
    let fourth = try await store.add(item("fourth"), now: date(5))
    expectSafe(fourth.prunedIDs == [third.entry.id])
    expectSafe(try await store.stats().pinnedCount == 1)
    try await store.setLimits(StoreLimits(maxUnpinnedItems: 10, maxTotalBytes: 10))
    let fifth = try await store.add(item("fifth"), now: date(6))
    expectSafe(fifth.prunedIDs == [second.entry.id, fourth.entry.id])
    expectSafe(try await store.stats().totalBytes == 8)
    try await store.setLimits(StoreLimits(maxUnpinnedItems: 0, maxTotalBytes: 0))
    let sixth = try await store.add(item("sixth", kind: .image), now: date(7))
    expectSafe(Set(sixth.prunedIDs) == Set([fifth.entry.id, sixth.entry.id]))
    expectSafe(try await store.stats().itemCount == 1)
    expectSafe(try await store.stats().pinnedCount == 1)
    expectSafe(try f.blobs().count == 1)
    var index = HistoryIndex(entries: try await store.loadIndex().entries)
    index.apply(sixth)
    expectSafe(index.results().history.isEmpty)
    try await store.close()
}

@Test func corruptIndexRowsAreSkippedAndBlobTamperingFails() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    let first = try await store.add(item("first-fixture"), now: date(1))
    _ = try await store.add(item("second-fixture"), now: date(2))
    let image = try await store.add(item("image-fixture", kind: .image), now: date(3))
    try f.sql { db in
        try db.transaction { try db.execute("UPDATE items SET preview_sealed = ? WHERE id = ?", [.blob(Data([0])), .text(first.entry.id.uuidString.lowercased())], operation: "test") }
    }
    let loaded = try await store.loadIndex()
    expectSafe(loaded.undecryptableCount == 1)
    expectSafe(loaded.entries.count == 2)
    let blob = try #require(f.blobs().first)
    var data = try Data(contentsOf: blob); data[data.count / 2] ^= 1
    try data.write(to: blob)
    await #expect(throws: (any Error).self) { _ = try await store.content(of: image.entry.id) }
    try await store.close()
}

@Test func plaintextAndTypesNeverReachDisk() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    let ascii = "unique-at-rest-\(UUID().uuidString)"
    let thai = "ทดสอบความลับกิ้\(UUID().uuidString)"
    let types = ["public.utf8-plain-text", "public.png"]
    _ = try await store.add(item(ascii + thai, type: types[0]), now: date(1))
    _ = try await store.add(item(String(repeating: ascii + thai, count: 1_000), type: types[0]), now: date(2))
    let secret = try await store.add(item(thai, secret: true), now: date(3))
    _ = try await store.add(item(ascii, kind: .image, type: types[1]), now: date(4))
    expectSafe(secret.entry.searchText.isEmpty)
    func scan() throws {
        for file in try f.files() {
            let data = try Data(contentsOf: file)
            for marker in [ascii, thai] + types {
                let absentUTF8 = data.range(of: Data(marker.utf8)) == nil
                let absentUTF16 = data.range(of: marker.data(using: .utf16LittleEndian)!) == nil
                expectSafe(absentUTF8)
                expectSafe(absentUTF16)
            }
        }
    }
    // Include live WAL/SHM as well as all files remaining after close/checkpoint.
    try scan()
    try await store.close()
    try scan()
}

@Test func failedTransactionRemovesNewBlobs() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    try f.sql { db in
        try db.transaction { try db.execute("CREATE TRIGGER fail_rep BEFORE INSERT ON representations BEGIN SELECT RAISE(ABORT, 'fixture'); END", operation: "test") }
    }
    await #expect(throws: (any Error).self) { _ = try await store.add(item("rollback-fixture", kind: .image), now: date(1)) }
    expectSafe(try f.blobs().isEmpty)
    expectSafe(try await store.stats().itemCount == 0)
    try await store.close()
}

@Test func rejectsOversizeAndEmptyRepresentations() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    var invalid = item("fixture")
    invalid.representations = []
    await #expect(throws: HistoryStoreError.invalidItem) { _ = try await store.add(invalid, now: date(1)) }
    invalid.representations = [Representation(type: "public.data", data: Data(count: HistoryStore.maximumItemBytes + 1))]
    await #expect(throws: HistoryStoreError.itemTooLarge) { _ = try await store.add(invalid, now: date(1)) }
    expectSafe(try await store.stats().itemCount == 0)
    try await store.close()
}

@Test func encryptedLabelAndSecretMetadataSurviveReopen() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    var input = item("metadata-fixture", secret: true)
    input.sourceApp = SourceApp(bundleID: "test.source", name: "Fixture App")
    input.secretSource = .manual
    input.expiresAt = date(100)
    let added = try await store.add(input, now: date(2))
    guard let key = try f.keys.existingKey() else { throw HistoryStoreError.keyMissing }
    let cipher = try ItemCipher(key: key)
    let label = "private-label-fixture"
    let sealed = try cipher.seal(Data(label.utf8), itemID: added.entry.id, field: "label")
    // Pin/label actions remain M2; seed their persisted columns directly for round-trip coverage.
    try f.sql { db in
        try db.transaction {
            try db.execute("UPDATE items SET label_sealed = ?, is_pinned = 1, pin_order = 7 WHERE id = ?",
                [.blob(sealed), .text(added.entry.id.uuidString.lowercased())], operation: "test")
        }
    }
    let before = try await store.loadIndex()
    expectSafe(before.entries.first?.label == label)
    expectSafe(before.entries.first?.secretSource == .manual)
    expectSafe(before.entries.first?.expiresAt == date(100))
    expectSafe(before.entries.first?.sourceApp == input.sourceApp)
    expectSafe(before.entries.first?.pinOrder == 7)
    try await store.close()
    let reopened = try f.open()
    let after = try await reopened.loadIndex()
    expectSafe(before.entries == after.entries)
    for file in try f.files() {
        expectSafe(try Data(contentsOf: file).range(of: Data(label.utf8)) == nil)
    }
    try await reopened.close()
}

@Test func wrongKeyDoesNotCleanBlobsAndTypeSwapsFail() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let store = try f.open()
    let first = try await store.add(item("type-first", kind: .image, type: "public.png"), now: date(1))
    let second = try await store.add(item("type-second", kind: .image, type: "public.jpeg"), now: date(2))
    try f.sql { db in
        try db.transaction {
            try db.execute("UPDATE representations SET type_sealed = (SELECT type_sealed FROM representations WHERE item_id = ?) WHERE item_id = ?",
                [.text(first.entry.id.uuidString.lowercased()), .text(second.entry.id.uuidString.lowercased())], operation: "test")
        }
    }
    await #expect(throws: (any Error).self) { _ = try await store.content(of: second.entry.id) }
    try await store.close()
    let orphan = f.directory.appendingPathComponent("blobs/orphan-fixture")
    try Data([0]).write(to: orphan)
    let wrong = MemoryKeyProvider(key: SymmetricKey(size: .bits256))
    #expect(throws: HistoryStoreError.keyMismatch) { _ = try HistoryStore.open(directory: f.directory, keys: wrong) }
    expectSafe(try f.blobs().count == 3)
    let reopened = try f.open()
    expectSafe(try f.blobs().count == 2)
    expectSafe(sameContent(try await reopened.content(of: first.entry.id), item("type-first", kind: .image, type: "public.png").representations))
    try await reopened.close()
}
