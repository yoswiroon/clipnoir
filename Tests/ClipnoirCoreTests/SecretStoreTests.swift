import Foundation
import Testing
@testable import ClipnoirCore

@Test func settingSecretClearsSealedFieldsAndUnmarkDerivesThemAgain() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let text = "  demo-at-rest-\(UUID().uuidString)\n\tsecond  "
    let input = item(text)
    let added = try await store.add(input, now: date(1)).entry
    let id = added.id
    let marked = try await store.setSecret(id, true, now: date(2), secretExpirySeconds: 10)
    expectSafe(marked.isSecret && marked.secretSource == .manual && marked.expiresAt == date(12))
    expectSafe(marked.charCount == text.count && marked.byteSize == text.utf8.count)
    expectSafe(marked.preview.isEmpty && marked.searchText.isEmpty)
    let fixtureKey = try fixture.keys.existingKey()
    let key = try #require(fixtureKey)
    let cipher = try ItemCipher(key: key)
    try fixture.sql { db in
        let fields = try db.query("SELECT preview_sealed, search_text_sealed FROM items", operation: "test") {
            (SQLiteDatabase.blob($0, 0), SQLiteDatabase.blob($0, 1))
        }
        let (preview, search) = try #require(fields.first)
        expectSafe(try cipher.open(preview, itemID: id, field: "preview").isEmpty)
        expectSafe(try cipher.open(search, itemID: id, field: "searchText").isEmpty)
        // A secret's index load should not even attempt to decrypt preview/search.
        try db.execute("UPDATE items SET preview_sealed = X'00', search_text_sealed = X'00'", operation: "test")
    }
    let loaded = try await store.loadIndex()
    expectSafe(loaded.entries.first == marked && loaded.undecryptableCount == 0)
    await #expect(throws: HistoryStoreError.itemNotFound) { _ = try await store.content(of: id, allowSecret: false) }
    expectSafe(sameContent(try await store.content(of: id), input.representations))
    for file in try fixture.files() {
        let bytes = try Data(contentsOf: file)
        expectSafe(bytes.range(of: Data(text.utf8)) == nil)
        expectSafe(bytes.range(of: Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)) == nil)
    }
    let unmarked = try await store.setSecret(id, false)
    expectSafe(!unmarked.isSecret && unmarked.secretSource == nil && unmarked.expiresAt == nil)
    expectSafe(unmarked.preview == text.split(whereSeparator: \.isWhitespace).joined(separator: " "))
    expectSafe(unmarked.searchText == text)
    try await store.close()
}

@Test func unmarkingImageAndFileUsesCapturePreviewRules() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let png = Representation(type: "public.png", data: try encodedImage("public.png"))
    for snapshot in [
        PasteboardSnapshot(changeCount: 1, representations: [png]),
        PasteboardSnapshot(changeCount: 2, representations: [], fileURLs: [
            URL(fileURLWithPath: "/tmp/demo one"), URL(fileURLWithPath: "/tmp/demo two")
        ])
    ] {
        guard case .record(let input) = CapturePolicy.decide(snapshot, state: .init()).decision else {
            Issue.record("Expected classified fixture")
            continue
        }
        let added = try await store.add(input, now: date(1)).entry
        let marked = try await store.setSecret(added.id, true, now: date(2))
        expectSafe(marked.preview.isEmpty && marked.searchText.isEmpty)
        expectSafe(marked.fileCount == input.fileCount)
        let unmarked = try await store.setSecret(added.id, false)
        expectSafe(unmarked.preview == input.preview && unmarked.searchText == input.searchText)
    }
    try await store.close()
}

@Test func dedupePromotesAndRefreshesSecretsAndPinControlsExpiry() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    let ordinary = item("dedupe-fixture")
    var secret = ordinary
    secret.isSecret = true
    secret.secretSource = .concealed
    secret.expiresAt = date(10)
    let base = try await store.add(ordinary, now: date(1)).entry
    let promoted = try await store.add(secret, now: date(2), secretExpirySeconds: 10).entry
    expectSafe(promoted.id == base.id && promoted.createdAt == base.createdAt && promoted.isSecret)
    expectSafe(promoted.secretSource == .concealed && promoted.expiresAt == date(12))
    expectSafe(promoted.preview.isEmpty && promoted.searchText.isEmpty)

    let refreshed = try await store.add(ordinary, now: date(3), secretExpirySeconds: 10).entry
    expectSafe(refreshed.id == base.id && refreshed.isSecret && refreshed.secretSource == .concealed)
    expectSafe(refreshed.lastUsedAt == date(3) && refreshed.expiresAt == date(13))
    let used = try await store.markUsed(base.id, now: date(4))
    expectSafe(used.expiresAt == date(13))
    let pinned = try await store.setPinned(base.id, true)
    expectSafe(pinned.isPinned && pinned.expiresAt == nil)
    let duplicatePin = try await store.add(secret, now: date(20), secretExpirySeconds: 10).entry
    expectSafe(duplicatePin.isPinned && duplicatePin.expiresAt == nil)
    let unpinned = try await store.setPinned(base.id, false, now: date(21), secretExpirySeconds: 10)
    expectSafe(!unpinned.isPinned && unpinned.expiresAt == date(31))
    let renewedWithoutExpiry = try await store.add(ordinary, now: date(23), secretExpirySeconds: 0).entry
    expectSafe(renewedWithoutExpiry.isSecret && renewedWithoutExpiry.expiresAt == nil)
    try await store.close()
}

@Test func expiryDeletesOnlyDueUnpinnedSecretsIncludingTheirBlobs() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let store = try fixture.open()
    var old = item("expired-image", kind: .image, secret: true, type: "public.png")
    old.expiresAt = date(8)
    let expired = try await store.add(old, now: date(1)).entry
    let otherExpired = try await store.setSecret(try await store.add(item("expired-text"), now: date(1)).entry.id,
                                                 true, now: date(3), secretExpirySeconds: 4)
    var future = item("future-image", kind: .image, secret: true, type: "public.png")
    future.expiresAt = date(9)
    let upcoming = try await store.add(future, now: date(1)).entry
    var pin = item("pinned-image", kind: .image, secret: true, type: "public.png")
    pin.expiresAt = date(2)
    let pinned = try await store.setPinned(try await store.add(pin, now: date(1)).entry.id, true)
    let never = try await store.add(item("nonexpiring", secret: true), now: date(1)).entry
    let nonSecret = try await store.add(item("ordinary"), now: date(1)).entry
    expectSafe(try fixture.blobs().count == 3)
    expectSafe(Set(try await store.deleteExpired(now: date(8))) == [expired.id, otherExpired.id])
    expectSafe(try fixture.blobs().count == 2)
    expectSafe(try await store.deleteExpired(now: date(8)).isEmpty)
    expectSafe(try await store.deleteExpired(now: date(9)) == [upcoming.id])
    expectSafe(try fixture.blobs().count == 1)
    let loaded = try await store.loadIndex()
    expectSafe(Set(loaded.entries.map(\.id)) == [pinned.id, never.id, nonSecret.id])
    try await store.close()
}

@Test func existingFileRowsCanBeReadAndThenMaskedWithCounts() async throws {
    let fixture = try StoreFixture(); defer { fixture.clean() }
    let initial = try fixture.open()
    let fileURLs = [URL(fileURLWithPath: "/tmp/migration-fixture-a"), URL(fileURLWithPath: "/tmp/migration-fixture-b")]
    let snapshot = PasteboardSnapshot(changeCount: 1, representations: [], fileURLs: fileURLs)
    guard case .record(let input) = CapturePolicy.decide(snapshot, state: .init()).decision else {
        Issue.record("Expected file fixture")
        return
    }
    let id = try await initial.add(input, now: date(1)).entry.id
    try await initial.close()
    try fixture.sql { db in
        try db.execute("ALTER TABLE items DROP COLUMN file_count", operation: "test")
    }
    let readOnly = try HistoryStore.openReadOnly(directory: fixture.directory, keys: fixture.keys)
    let legacy = try await readOnly.loadIndex()
    expectSafe(legacy.entries.first?.fileCount == nil && legacy.entries.first?.preview == input.preview)
    try await readOnly.close()
    let updated = try fixture.open()
    let entry = try await updated.setSecret(id, true, now: date(2))
    expectSafe(entry.fileCount == 2 && entry.preview.isEmpty && entry.searchText.isEmpty)
    try await updated.close()
}
