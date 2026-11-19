import Foundation
import ClipnoirCore
import OSLog

extension HistoryStoreError {
    /// Only fixed case names may enter logs; associated error details are omitted.
    var caseName: String {
        switch self {
        case .keyMissing: "keyMissing"
        case .keyUnusable: "keyUnusable"
        case .keyMismatch: "keyMismatch"
        case .unsupportedSchema: "unsupportedSchema"
        case .invalidItem: "invalidItem"
        case .itemTooLarge: "itemTooLarge"
        case .itemNotFound: "itemNotFound"
        case .pinLimit: "pinLimit"
        case .invalidPinMove: "invalidPinMove"
        case .corruptRow: "corruptRow"
        case .closed: "closed"
        case .sqlite: "sqlite"
        case .io: "io"
        }
    }
}

@MainActor
final class HistoryModel {
    enum State: Equatable { case loading, ready, failed(HistoryStoreError) }
    private(set) var state: State = .loading
    private(set) var index = HistoryIndex()
    private var store: HistoryStore?
    private var benchmarkContent: [ItemID: [Representation]] = [:]
    var onChange: (() -> Void)?
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "capture")

    private var directory: URL?
    private var keys: (any DataKeyProvider)?
    private var busy = false
    private var writing = false
    private var waitingWriters: [CheckedContinuation<Void, Never>] = []
    var failure: HistoryFailure? {
        if case .failed(let error) = state { return HistoryFailure(error) }
        return nil
    }

    func load(directory: URL? = nil, keyFixture: SyntheticHistory.KeyFixture? = nil) async {
        guard !busy, state != .ready else { return }
        if self.directory == nil {
            self.directory = directory ?? HistoryStore.defaultDirectory()
            keys = directory != nil ? SyntheticHistory.provider(fixture: keyFixture) : KeychainDataKeyProvider()
        }
        await retry()
    }

    func retry() async {
        guard !busy, state != .ready, let directory, let keys else { return }
        busy = true
        defer { busy = false }
        state = .loading; onChange?()
        do {
            if let store { try await store.close(); self.store = nil }
            let opened = try await Task.detached {
                try HistoryStore.open(directory: directory, keys: keys)
            }.value
            store = opened
            let loaded = try await opened.loadIndex()
            let prepared = await Task.detached {
                HistoryIndex(entries: loaded.entries, unindexedUnpinnedIDs: loaded.unindexedUnpinnedIDs)
            }.value
            index = prepared; state = .ready
            logger.info("history entries=\(loaded.entries.count, privacy: .public) undecryptable=\(loaded.undecryptableCount, privacy: .public)")
            onChange?()
        } catch { fail(error) }
    }

    /// The caller must obtain explicit confirmation before invoking this method.
    func resetAndReload() async {
        guard !busy, failure?.offersReset == true, let directory, let keys else { return }
        busy = true
        state = .loading; onChange?()
        do {
            if let store { try await store.close(); self.store = nil }
            try await Task.detached { try HistoryStore.reset(directory: directory, keys: keys) }.value
            index = HistoryIndex()
            busy = false
            await retry()
        } catch {
            busy = false
            // A reset failure is a read/recovery problem, never another reset offer.
            fail(HistoryStoreError.io(operation: "reset", code: (error as NSError).code))
        }
    }
    func add(_ item: NewItem) async {
        await beginWrite()
        defer { endWrite() }
        guard state == .ready, let store else { return }
        do {
            let result = try await store.add(item, now: item.createdAt)
            index.apply(result)
            onChange?()
        } catch {
            let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
            switch failure {
            case .keyMissing, .keyUnusable, .keyMismatch, .unsupportedSchema, .closed:
                fail(failure)
            case .invalidItem, .itemTooLarge, .sqlite, .io, .corruptRow, .itemNotFound, .pinLimit, .invalidPinMove:
                logger.error("history item_skipped error=\(failure.caseName, privacy: .public)")
            }
        }
    }
    func installBenchmark() {
        let entries = SyntheticHistory.benchmarkEntries()
        index = HistoryIndex(entries: entries)
        benchmarkContent = Dictionary(uniqueKeysWithValues: entries.map {
            ($0.id, [Representation(type: CapturePolicy.plainType, data: Data($0.preview.utf8))])
        })
        state = .ready
        onChange?()
    }
    func content(of id: ItemID) async throws -> [Representation] {
        if let content = benchmarkContent[id] { return content }
        guard let store else { throw HistoryStoreError.closed }
        // HistoryStore is an actor, so disk reads/decryption execute on its executor.
        return try await store.content(of: id)
    }
    func markUsed(_ id: ItemID) async {
        let now = Date()
        try? await edit { store in
            self.index.update(try await store.markUsed(id, now: now))
        }
    }
    func pin(_ id: ItemID) async throws {
        try await edit { store in self.index.update(try await store.setPinned(id, true)) }
    }
    func unpin(_ id: ItemID) async throws {
        try await edit { store in self.index.update(try await store.setPinned(id, false)) }
    }
    func togglePin(_ id: ItemID) async throws {
        try await edit { store in
            guard let entry = self.index.entry(for: id) else { throw HistoryStoreError.itemNotFound }
            self.index.update(try await store.setPinned(id, !entry.isPinned))
        }
    }
    func movePin(_ id: ItemID, to index: Int) async throws {
        try await edit { store in self.index.update(try await store.movePin(id, to: index)) }
    }
    func setLabel(_ id: ItemID, label: String?) async throws {
        try await edit { store in self.index.update(try await store.setLabel(id, label: label)) }
    }
    func delete(_ id: ItemID) async throws {
        try await edit { store in
            try await store.delete(id)
            self.index.remove([id])
        }
    }
    func clearUnpinned() async throws {
        try await edit { store in self.index.remove(try await store.clearUnpinned()) }
    }
    private func edit(_ change: (HistoryStore) async throws -> Void) async throws {
        await beginWrite()
        defer { endWrite() }
        do {
            guard state == .ready, let store else { throw HistoryStoreError.closed }
            try await change(store)
            onChange?()
        } catch {
            let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
            logger.error("history edit error=\(failure.caseName, privacy: .public)")
            throw failure
        }
    }
    // Keep store writes and their index updates in the same order across actor hops.
    private func beginWrite() async {
        if writing {
            await withCheckedContinuation { waitingWriters.append($0) }
        } else {
            writing = true
        }
    }
    private func endWrite() {
        if waitingWriters.isEmpty { writing = false }
        else { waitingWriters.removeFirst().resume() }
    }
    private func fail(_ error: any Error) {
        let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
        state = .failed(failure)
        logger.error("history error=\(failure.caseName, privacy: .public)")
        onChange?()
    }
}
