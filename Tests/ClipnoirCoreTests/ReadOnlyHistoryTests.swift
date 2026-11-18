import Foundation
import CryptoKit
import Testing
@testable import ClipnoirCore

@Test func readOnlyMissingDatabaseCreatesNothing() throws {
    let f = try StoreFixture(); defer { f.clean() }
    let missing = f.directory.appendingPathComponent("absent")
    do {
        _ = try HistoryStore.openReadOnly(directory: missing, keys: f.keys)
        Issue.record("Expected missing database failure")
    } catch {}
    expectSafe(!FileManager.default.fileExists(atPath: missing.path))
    expectSafe(try f.files().isEmpty)
    expectSafe(f.keys.state.withLock { $0.creates } == 0)
}
@Test func readOnlyValidationAndLiveWAL() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let writer = try f.open()
    _ = try await writer.add(item("fixture"), now: date(1))
    let before = Set(try f.files())
    let reader = try HistoryStore.openReadOnly(directory: f.directory, keys: f.keys)
    expectSafe(try await reader.stats().itemCount == 1)
    _ = try await writer.add(item("another fixture"), now: date(2))
    expectSafe(try await reader.stats().itemCount == 2)
    expectSafe(try await reader.loadIndex().entries.count == 2)
    let diagnostics = try await reader.diagnostics()
    expectSafe(diagnostics.totals.itemCount == 2 && diagnostics.textCount == 2)
    expectSafe(diagnostics.imageCount == 0 && diagnostics.fileCount == 0 && diagnostics.undecryptableCount == 0)
    expectSafe(diagnostics.lastKind == .text && diagnostics.lastRepresentationCount == 1 && diagnostics.lastCharacterCount == 15)
    expectSafe(Set(try f.files()) == before)
    expectSafe(f.keys.state.withLock { $0.creates } == 1)
    let missing = MemoryKeyProvider()
    #expect(throws: HistoryStoreError.keyMissing) { _ = try HistoryStore.openReadOnly(directory: f.directory, keys: missing) }
    expectSafe(missing.state.withLock { $0.creates } == 0)
    let wrong = MemoryKeyProvider(key: SymmetricKey(size: .bits256))
    #expect(throws: HistoryStoreError.keyMismatch) { _ = try HistoryStore.openReadOnly(directory: f.directory, keys: wrong) }
    expectSafe(wrong.state.withLock { $0.creates } == 0)
    try await reader.close()
    try await writer.close()
    try f.sql { try $0.execute("PRAGMA user_version = 2", operation: "fixture") }
    #expect(throws: HistoryStoreError.unsupportedSchema) { _ = try HistoryStore.openReadOnly(directory: f.directory, keys: f.keys) }
}

@Test func readOnlyDoesNotCleanOrRewriteFiles() async throws {
    let f = try StoreFixture(); defer { f.clean() }
    let writer = try f.open()
    try await writer.close()
    let orphan = f.directory.appendingPathComponent("blobs/orphan")
    try Data([1, 2, 3]).write(to: orphan)
    let database = f.directory.appendingPathComponent("clipnoir.sqlite")
    let before = try Data(contentsOf: database)
    let files = Set(try f.files())
    let reader = try HistoryStore.openReadOnly(directory: f.directory, keys: f.keys)
    expectSafe(try await reader.stats().itemCount == 0)
    try await reader.close()
    expectSafe(try Data(contentsOf: database) == before)
    expectSafe(try Data(contentsOf: orphan) == Data([1, 2, 3]))
    expectSafe(files == Set(try f.files()))
    expectSafe(f.keys.state.withLock { $0.creates } == 1)
}
