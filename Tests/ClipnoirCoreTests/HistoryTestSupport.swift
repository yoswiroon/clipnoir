import CryptoKit
import Foundation
import Synchronization
import Testing
@testable import ClipnoirCore

final class MemoryKeyProvider: DataKeyProvider {
    struct State: Sendable {
        var key: SymmetricKey?
        var unusable = false
        var creates = 0
        var deletes = 0
    }
    let state: Mutex<State>
    init(key: SymmetricKey? = nil) { state = Mutex(State(key: key)) }
    func existingKey() throws -> SymmetricKey? {
        try state.withLock {
            if $0.unusable { throw HistoryStoreError.keyUnusable }
            return $0.key
        }
    }
    func createKey() throws -> SymmetricKey {
        try state.withLock {
            guard $0.key == nil else { throw HistoryStoreError.keyMismatch }
            let key = SymmetricKey(size: .bits256)
            $0.key = key; $0.creates += 1
            return key
        }
    }
    func deleteKey() throws { state.withLock { $0.key = nil; $0.deletes += 1 } }
}
struct StoreFixture {
    let directory: URL
    let keys = MemoryKeyProvider()
    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("clipnoir-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    func clean() { try? FileManager.default.removeItem(at: directory) }
    func open(limits: StoreLimits = StoreLimits()) throws -> HistoryStore {
        try HistoryStore.open(directory: directory, keys: keys, limits: limits)
    }
    func sql<T>(_ body: (SQLiteDatabase) throws -> T) throws -> T {
        let db = try SQLiteDatabase(url: directory.appendingPathComponent("clipnoir.sqlite"))
        defer { try? db.close() }
        return try body(db)
    }
    func files() throws -> [URL] {
        let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: [.isRegularFileKey])!
        return try enumerator.compactMap { $0 as? URL }.filter { try $0.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true }
    }
    func blobs() throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: directory.appendingPathComponent("blobs"), includingPropertiesForKeys: nil)
    }
}
func date(_ seconds: Double) -> Date { Date(timeIntervalSince1970: seconds) }
func item(_ text: String, kind: ClipKind = .text, secret: Bool = false, created: Double = 1,
          type: String = "public.utf8-plain-text") -> NewItem {
    NewItem(kind: kind, representations: [Representation(type: type, data: Data(text.utf8))],
        preview: text, searchText: text, charCount: text.count, createdAt: date(created), isSecret: secret)
}
// Return only a Boolean to assertions: failures cannot dump clipboard fixtures or key bytes.
func sameContent(_ lhs: [Representation], _ rhs: [Representation]) -> Bool {
    let key = SymmetricKey(size: .bits256)
    guard lhs.count == rhs.count else { return false }
    return zip(lhs, rhs).allSatisfy {
        $0.type == $1.type && HMAC<SHA256>.authenticationCode(for: $0.data, using: key) == HMAC<SHA256>.authenticationCode(for: $1.data, using: key)
    }
}

// Assertions capture only the Boolean, never the fixture-bearing expression's operands.
func expectSafe(_ value: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(value, sourceLocation: sourceLocation)
}
