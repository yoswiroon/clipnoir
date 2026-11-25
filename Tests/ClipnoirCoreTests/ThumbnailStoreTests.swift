import CryptoKit
import Foundation
import Testing
@testable import ClipnoirCore

private func capturedImage(_ width: Int, created: Double = 1, secret: Bool = false) throws -> NewItem {
    let snapshot = PasteboardSnapshot(changeCount: 1,
        representations: [.init(type: "public.png", data: try encodedImage("public.png", width: width))],
        itemTypes: secret ? [[CaptureMarkers.concealedType]] : [], createdAt: date(created))
    guard case .record(let image) = CapturePolicy.decide(snapshot, state: CaptureState()).decision else {
        throw HistoryStoreError.invalidItem
    }
    return image
}

private func thumbnailIsStored(_ fixture: StoreFixture, for id: ItemID) throws -> Bool {
    try fixture.sql { db in
        try db.query("SELECT thumbnail_sealed IS NOT NULL FROM items WHERE id = ?", [.text(id.uuidString.lowercased())],
                     operation: "fixture") { SQLiteDatabase.int($0, 0) == 1 }.first == true
    }
}

@Test func capturedImagesStoreThumbnailsOnlyWhenNonSecret() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let plain = try capturedImage(30)
    let secret = try capturedImage(31, secret: true)
    let plainID = try await store.add(plain, now: date(1)).entry.id
    let secretID = try await store.add(secret, now: date(2)).entry.id
    expectSafe(plain.thumbnail != nil && secret.thumbnail == nil)
    expectSafe(try await store.thumbnail(of: plainID) == plain.thumbnail)
    expectSafe(try await store.thumbnail(of: secretID) == nil)
    expectSafe(try !thumbnailIsStored(fixture, for: secretID))

    let concealedDuplicate = try capturedImage(30, secret: true)
    let duplicate = try await store.add(concealedDuplicate, now: date(3))
    #expect(duplicate.entry.id == plainID && duplicate.entry.isSecret)
    _ = try await store.add(plain, now: date(4))
    expectSafe(try !thumbnailIsStored(fixture, for: plainID))
    try await store.close()
}

@Test func markingSecretClearsThumbnailAndUnmarkingAllowsBackfill() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let captured = try capturedImage(45)
    let id = try await store.add(captured, now: date(1)).entry.id
    guard let thumbnail = captured.thumbnail else { throw HistoryStoreError.invalidItem }
    _ = try await store.setSecret(id, true, now: date(2))
    expectSafe(try !thumbnailIsStored(fixture, for: id))
    expectSafe(try await store.thumbnail(of: id) == nil)
    expectSafe(try await store.imageDataForThumbnail(of: id) == nil)
    expectSafe(try await !store.saveThumbnail(thumbnail, for: id))

    _ = try await store.setSecret(id, false)
    expectSafe(try await store.imagesMissingThumbnails(limit: 1).map(\.id) == [id])
    guard let source = try await store.imageDataForThumbnail(of: id),
          let rebuilt = ImageThumbnail.make(from: source) else { throw HistoryStoreError.invalidItem }
    expectSafe(try await store.saveThumbnail(rebuilt, for: id))
    expectSafe(try await store.thumbnail(of: id) == thumbnail)
    try await store.close()
}

@Test func thumbnailCiphertextAuthenticatesItsItemAndField() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let item = try capturedImage(30)
    let first = try await store.add(item, now: date(1)).entry.id
    let second = try await store.add(capturedImage(40), now: date(2)).entry.id
    let sealed = try fixture.sql { db in
        try db.query("SELECT thumbnail_sealed FROM items WHERE id = ?", [.text(first.uuidString.lowercased())],
            operation: "fixture") { SQLiteDatabase.blob($0, 0) }[0]
    }
    guard let key = try fixture.keys.existingKey() else { throw HistoryStoreError.keyMissing }
    let cipher = try ItemCipher(key: key)
    expectSafe(sealed != item.thumbnail)
    expectSafe(try cipher.open(sealed, itemID: first, field: "thumbnail") == item.thumbnail)
    #expect(throws: CryptoKitError.authenticationFailure) {
        _ = try cipher.open(sealed, itemID: first, field: "preview")
    }
    try fixture.sql { db in
        try db.execute("UPDATE items SET thumbnail_sealed = ? WHERE id = ?",
            [.blob(sealed), .text(second.uuidString.lowercased())], operation: "fixture")
    }
    await #expect(throws: CryptoKitError.authenticationFailure) {
        _ = try await store.thumbnail(of: second)
    }
    var damaged = sealed
    damaged[damaged.startIndex] ^= 1
    try fixture.sql { db in
        try db.execute("UPDATE items SET thumbnail_sealed = ? WHERE id = ?",
            [.blob(damaged), .text(first.uuidString.lowercased())], operation: "fixture")
    }
    await #expect(throws: CryptoKitError.authenticationFailure) {
        _ = try await store.thumbnail(of: first)
    }
    try await store.close()
}

@Test func v1ThumbnailMigrationKeepsReadOnlyCompatibility() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let original = try fixture.open()
    let image = try capturedImage(30)
    let id = try await original.add(image, now: date(1)).entry.id
    try await original.close()
    try fixture.sql { try $0.execute("ALTER TABLE items DROP COLUMN thumbnail_sealed", operation: "fixture") }
    let oldReader = try HistoryStore.openReadOnly(directory: fixture.directory, keys: fixture.keys)
    expectSafe(try await oldReader.loadIndex().entries.map(\.id) == [id])
    expectSafe(try await oldReader.thumbnail(of: id) == nil)
    expectSafe(try await oldReader.recentThumbnailIDs(limit: 30).isEmpty)
    try await oldReader.close()

    let migrated = try fixture.open()
    try fixture.sql { db in
        let version = try db.query("PRAGMA user_version", operation: "fixture") { SQLiteDatabase.int($0, 0) }
        let info = try db.query("PRAGMA table_info(items)", operation: "fixture") {
            SQLiteDatabase.text($0, 1) == "thumbnail_sealed" && SQLiteDatabase.text($0, 2) == "BLOB" && SQLiteDatabase.int($0, 3) == 0
        }
        #expect(version == [1] && info.contains(true))
    }
    guard let thumbnail = image.thumbnail else { throw HistoryStoreError.invalidItem }
    try await migrated.saveThumbnail(thumbnail, for: id)
    let reader = try HistoryStore.openReadOnly(directory: fixture.directory, keys: fixture.keys)
    expectSafe(try await reader.thumbnail(of: id) == thumbnail)
    expectSafe(try await reader.recentThumbnailIDs(limit: 30) == [id])
    try await reader.close()
    try await migrated.close()
}

@Test func thumbnailBackfillPagesMissingImagesNewestFirst() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    var older = try capturedImage(30, created: 1)
    var newer = try capturedImage(40, created: 2)
    older.thumbnail = nil
    newer.thumbnail = nil
    let olderID = try await store.add(older, now: date(10)).entry.id
    let newerID = try await store.add(newer, now: date(2)).entry.id
    _ = try await store.setPinned(olderID, true)
    let ready = try capturedImage(50, created: 3)
    let readyID = try await store.add(ready, now: date(3)).entry.id
    _ = try await store.add(capturedImage(60, created: 4, secret: true), now: date(4))
    let textID = try await store.add(item("fixture", created: 5), now: date(5)).entry.id
    let fileID = try await store.add(item("fixture file", kind: .file, created: 6), now: date(6)).entry.id
    let first = try #require(await store.imagesMissingThumbnails(limit: 1).first)
    #expect(first.id == newerID)
    expectSafe(try await store.imagesMissingThumbnails(limit: 10, after: first).map(\.id) == [olderID])
    expectSafe(try await store.recentThumbnailIDs(limit: 30) == [readyID])
    guard let thumbnail = ready.thumbnail else { throw HistoryStoreError.invalidItem }
    expectSafe(try await !store.saveThumbnail(thumbnail, for: textID))
    expectSafe(try await !store.saveThumbnail(thumbnail, for: fileID))
    let recaptured = try await store.add(capturedImage(30), now: date(11))
    #expect(recaptured.entry.id == olderID)
    expectSafe(try await store.thumbnail(of: olderID) != nil)
    expectSafe(try await store.recentThumbnailIDs(limit: 1) == [olderID])
    try await store.close()
}

@Test func thumbnailLifetimeFollowsDeletedPrunedClearedAndResetRows() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open(limits: StoreLimits(maxUnpinnedItems: 1))
    let oldest = try await store.add(capturedImage(30), now: date(1)).entry.id
    let added = try await store.add(capturedImage(40), now: date(2))
    #expect(added.prunedIDs == [oldest])
    expectSafe(try await store.thumbnail(of: oldest) == nil)
    let deleted = added.entry.id
    try await store.delete(deleted)
    expectSafe(try await store.thumbnail(of: deleted) == nil)

    let pin = try await store.add(capturedImage(50), now: date(3)).entry.id
    _ = try await store.setPinned(pin, true)
    let unpinned = try await store.add(capturedImage(60), now: date(4)).entry.id
    expectSafe(try await store.clearUnpinned() == [unpinned])
    expectSafe(try await store.thumbnail(of: unpinned) == nil)
    expectSafe(try await store.thumbnail(of: pin) != nil)
    try await store.close()
    try HistoryStore.reset(directory: fixture.directory, keys: fixture.keys)
    let fresh = try fixture.open()
    expectSafe(try await fresh.thumbnail(of: pin) == nil)
    try await fresh.close()
}
