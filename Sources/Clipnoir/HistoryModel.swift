import Foundation
import ClipnoirCore
import OSLog

extension HistoryStoreError {
    /// Only fixed case names may enter logs; associated error details are omitted.
    var caseName: String {
        switch self {
        case .keyMissing: "keyMissing"
        case .keyUnavailable: "keyUnavailable"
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
    private(set) var createdEmptyStore = false
    private(set) var index = HistoryIndex()
    let thumbnails = HistoryThumbnails()
    private var store: HistoryStore?
    private let defaults: UserDefaults
    private var appliedExpirySeconds: Int
    private(set) var captureGeneration = 0
    private var benchmarkContent: [ItemID: [Representation]] = [:]
    var onChange: (() -> Void)?
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "capture")

    private var directory: URL?
    private var keys: (any DataKeyProvider)?
    private var busy = false
    private var closing = false
    private var waitingForLoad: CheckedContinuation<Void, Never>?
    private var writing = false
    private var waitingWriters: [CheckedContinuation<Void, Never>] = []
    private var expiryTask: Task<Void, Never>?
    private var keyRetryTask: Task<Void, Never>?
    private var scheduledSweep: Date?
    var dataDirectory: URL? { directory }
    var historyState: DiagnosticsHistoryState {
        switch state {
        case .ready: .ready
        case .loading: .loading
        case .failed: .failed
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        appliedExpirySeconds = SecretSettings(defaults: defaults).secretExpirySeconds
    }
    var failure: HistoryFailure? {
        if case .failed(let error) = state { return HistoryFailure(error) }
        return nil
    }

    func load(directory: URL? = nil, keyFixture: SyntheticHistory.KeyFixture? = nil) async {
        guard !busy, state != .ready else { return }
        if self.directory == nil {
            self.directory = directory ?? HistoryStore.defaultDirectory()
            keys = directory.map { SyntheticHistory.provider(fixture: keyFixture, directory: $0) } ?? KeychainDataKeyProvider()
        }
        await retry()
    }

    func retry() async {
        guard !closing, !busy, state != .ready, let directory, let keys else { return }
        busy = true
        createdEmptyStore = false
        defer {
            busy = false
            waitingForLoad?.resume()
            waitingForLoad = nil
        }
        if failure != .keyUnavailable { state = .loading; onChange?() }
        do {
            if let store { try await store.close(); self.store = nil }
            let limits = StoreLimits(maxUnpinnedItems: SettingsDefaults.maxItems(defaults))
            let opened = try await Task.detached {
                try HistoryStore.open(directory: directory, keys: keys, limits: limits)
            }.value
            store = opened
            let expirySeconds = SecretSettings(defaults: defaults).secretExpirySeconds
            _ = try await opened.updateSecretExpiry(previousSeconds: appliedExpirySeconds, seconds: expirySeconds)
            appliedExpirySeconds = expirySeconds
            _ = try await opened.deleteExpired(now: Date())
            try await opened.setLimits(limits)
            let loaded = try await opened.loadIndex()
            let prepared = await Task.detached {
                HistoryIndex(entries: loaded.entries, unindexedUnpinnedIDs: loaded.unindexedUnpinnedIDs)
            }.value
            createdEmptyStore = opened.createdEmptyStore
            index = prepared; state = .ready
            keyRetryTask?.cancel()
            keyRetryTask = nil
            scheduleExpirySweep()
            logger.info("history entries=\(loaded.entries.count, privacy: .public) undecryptable=\(loaded.undecryptableCount, privacy: .public)")
            if !closing { thumbnails.setStore(opened) }
            onChange?()
        } catch { fail(error) }
    }

    func retryUnavailableKey() async {
        guard failure == .keyUnavailable else { return }
        await retry()
    }

    private func scheduleKeyRetry() {
        guard !closing else { return }
        guard failure == .keyUnavailable else {
            keyRetryTask?.cancel()
            keyRetryTask = nil
            return
        }
        guard keyRetryTask == nil else { return }
        keyRetryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(5 * 60)) }
            catch { return }
            guard let self else { return }
            keyRetryTask = nil
            await retryUnavailableKey()
        }
    }

    /// The caller must obtain explicit confirmation before invoking this method.
    func resetAndReload() async {
        await beginWrite()
        defer { endWrite() }
        guard !closing, !busy, state == .ready || failure?.offersReset == true, let directory, let keys else { return }
        busy = true
        captureGeneration &+= 1
        thumbnails.setStore(nil)
        expiryTask?.cancel()
        expiryTask = nil
        scheduledSweep = nil
        index = HistoryIndex()
        state = .loading; onChange?()
        do {
            if let store { try await store.close(); self.store = nil }
            try await Task.detached { try HistoryStore.reset(directory: directory, keys: keys) }.value
            busy = false
            await retry()
        } catch {
            busy = false
            // A reset failure is a read/recovery problem, never another reset offer.
            fail(HistoryStoreError.io(operation: "reset", code: (error as NSError).code))
        }
    }
    func add(_ item: NewItem, secretExpirySeconds: Int = SecretSettings.defaultExpirySeconds, generation: Int? = nil) async {
        await beginWrite()
        defer { endWrite() }
        guard state == .ready, let store, generation == nil || generation == captureGeneration else { return }
        do {
            var item = item
            let seconds = generation == nil ? secretExpirySeconds : SecretSettings(defaults: defaults).secretExpirySeconds
            if generation != nil, item.isSecret {
                item.expiresAt = SecretSettings.expiry(from: item.createdAt, seconds: seconds)
            }
            let result = try await store.add(item, now: item.createdAt, secretExpirySeconds: seconds)
            index.apply(result)
            for id in result.prunedIDs { thumbnails.invalidate(id) }
            if result.entry.isSecret {
                thumbnails.invalidate(result.entry.id)
            } else if item.thumbnail != nil {
                thumbnails.thumbnailStored(result.entry.id, in: store)
            }
            scheduleExpirySweep()
            onChange?()
        } catch {
            let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
            switch failure {
            case .keyMissing, .keyUnavailable, .keyUnusable, .keyMismatch, .unsupportedSchema, .closed:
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
    func content(of id: ItemID, allowSecret: Bool = false) async throws -> [Representation] {
        if let content = benchmarkContent[id] { return content }
        guard let store else { throw HistoryStoreError.closed }
        // HistoryStore is an actor, so disk reads/decryption execute on its executor.
        return try await store.content(of: id, allowSecret: allowSecret)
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
        try await edit { store in
            self.index.update(try await store.setPinned(id, false, secretExpirySeconds: SecretSettings(defaults: self.defaults).secretExpirySeconds))
        }
    }
    func togglePin(_ id: ItemID) async throws {
        try await edit { store in
            guard let entry = self.index.entry(for: id) else { throw HistoryStoreError.itemNotFound }
            self.index.update(try await store.setPinned(id, !entry.isPinned, secretExpirySeconds: SecretSettings(defaults: self.defaults).secretExpirySeconds))
        }
    }
    func setSecret(_ id: ItemID, _ secret: Bool) async throws {
        try await edit { store in try await self.updateSecret(id, secret, in: store) }
    }
    func toggleSecret(_ id: ItemID) async throws {
        try await edit { store in
            guard let entry = self.index.entry(for: id) else { throw HistoryStoreError.itemNotFound }
            try await self.updateSecret(id, !entry.isSecret, in: store)
        }
    }
    private func updateSecret(_ id: ItemID, _ secret: Bool, in store: HistoryStore) async throws {
        let seconds = SecretSettings(defaults: defaults).secretExpirySeconds
        let wasSecret = index.entry(for: id)?.isSecret == true
        let updated = try await store.setSecret(id, secret, secretExpirySeconds: seconds)
        index.update(updated)
        if updated.isSecret {
            thumbnails.invalidate(id)
        } else if wasSecret, updated.kind == .image {
            thumbnails.scheduleBackfill()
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
            self.thumbnails.invalidate(id)
        }
    }
    func clearUnpinned() async throws {
        try await edit { store in
            self.index.remove(try await store.clearUnpinned())
            self.thumbnails.clearCache()
        }
    }
    func setItemLimit(_ count: Int) async throws {
        try await edit { store in
            let pruned = try await store.setLimits(StoreLimits(maxUnpinnedItems: count))
            self.index.remove(pruned)
            for id in pruned { self.thumbnails.invalidate(id) }
        }
    }
    func storageStats() async -> HistoryStorageStats? {
        guard state == .ready, let store else { return nil }
        let generation = captureGeneration
        let stats = try? await store.storageStats()
        return generation == captureGeneration && state == .ready ? stats : nil
    }
    func reconfigureExpiry() async {
        guard state == .ready else { return }
        try? await edit { store in
            let seconds = SecretSettings(defaults: self.defaults).secretExpirySeconds
            guard self.appliedExpirySeconds != seconds else { return }
            let deadlines = try await store.updateSecretExpiry(previousSeconds: self.appliedExpirySeconds, seconds: seconds)
            self.appliedExpirySeconds = seconds
            for deadline in deadlines {
                self.index.updateDeadline(deadline)
            }
            self.expiryTask?.cancel()
            self.expiryTask = nil
            self.scheduledSweep = nil
            do { self.index.remove(try await store.deleteExpired(now: Date())) }
            catch { self.scheduleExpirySweep() }
        }
    }
    private func edit(_ change: (HistoryStore) async throws -> Void) async throws {
        await beginWrite()
        defer { endWrite() }
        do {
            guard state == .ready, let store else { throw HistoryStoreError.closed }
            try await change(store)
            scheduleExpirySweep()
            onChange?()
        } catch {
            let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
            logger.error("history edit error=\(failure.caseName, privacy: .public)")
            throw failure
        }
    }
    private func scheduleExpirySweep(retryAfterFailure: Bool = false) {
        guard !closing, state == .ready, store != nil else { return }
        let now = Date()
        let periodic = now.addingTimeInterval(60)
        let next = retryAfterFailure ? periodic : min(index.nextSecretExpiry ?? periodic, periodic)
        if let scheduledSweep, scheduledSweep <= next { return }
        expiryTask?.cancel()
        scheduledSweep = next
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(max(0, next.timeIntervalSince(now)))) }
            catch { return }
            guard let self else { return }
            await self.sweepExpired()
        }
    }
    private func sweepExpired() async {
        await beginWrite()
        defer { endWrite() }
        guard !Task.isCancelled else { return }
        scheduledSweep = nil
        expiryTask = nil
        guard state == .ready, let store else { return }
        do {
            let expired = try await store.deleteExpired(now: Date())
            if !expired.isEmpty {
                index.remove(expired)
                onChange?()
            }
            scheduleExpirySweep()
        } catch {
            logger.error("expiry error=\((error as? HistoryStoreError)?.caseName ?? "io", privacy: .public)")
            scheduleExpirySweep(retryAfterFailure: true)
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

    func finishForTermination() async {
        closing = true
        thumbnails.setStore(nil)
        expiryTask?.cancel()
        keyRetryTask?.cancel()
        await beginWrite()
        defer { endWrite() }
        // The initial load and a key retry can open a store outside the writer queue.
        if busy { await withCheckedContinuation { waitingForLoad = $0 } }
        let opened = store
        store = nil
        try? await opened?.close()
    }

    private func fail(_ error: any Error) {
        let failure = error as? HistoryStoreError ?? .io(operation: "history", code: 0)
        state = .failed(failure)
        thumbnails.setStore(nil)
        scheduleKeyRetry()
        expiryTask?.cancel()
        expiryTask = nil
        scheduledSweep = nil
        logger.error("history error=\(failure.caseName, privacy: .public)")
        onChange?()
    }
}
