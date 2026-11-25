import ClipnoirCore
import ImageIO

@MainActor
final class HistoryThumbnails {
    private static let cacheLimit = 200
    private var store: HistoryStore?
    private var sharing = false
    private var cache: [ItemID: CGImage] = [:]
    private var cacheOrder: [ItemID] = []
    private var loads: [ItemID: Task<Void, Never>] = [:]
    private var prewarm: Task<Void, Never>?
    private var backfill: Task<Void, Never>?
    private var backfillRequested = false
    var onAvailabilityChange: ((ItemID) -> Void)?
    var hasCachedImages: Bool { !cache.isEmpty }

    func setStore(_ store: HistoryStore?) {
        clearCache()
        backfill?.cancel()
        backfill = nil
        backfillRequested = false
        self.store = store
        startPrewarm()
        scheduleBackfill()
    }

    func setSharing(_ enabled: Bool) {
        guard sharing != enabled else { return }
        sharing = enabled
        clearCache()
        startPrewarm()
    }

    func cached(_ id: ItemID) -> CGImage? { cache[id] }

    func invalidate(_ id: ItemID) {
        loads.removeValue(forKey: id)?.cancel()
        if cache.removeValue(forKey: id) != nil { cacheOrder.removeAll { $0 == id } }
    }

    func clearCache() {
        prewarm?.cancel()
        prewarm = nil
        for load in loads.values { load.cancel() }
        loads.removeAll()
        cache.removeAll()
        cacheOrder.removeAll()
    }

    @discardableResult
    func request(_ id: ItemID) -> Task<Void, Never>? {
        guard !sharing, let store, cache[id] == nil else { return nil }
        if let load = loads[id] { return load }
        let load = Task(priority: .utility) { [weak self] in
            let image = await Self.loadThumbnail(id, from: store)
            guard let self, !Task.isCancelled else { return }
            loads[id] = nil
            guard let image else { return }
            if cacheOrder.count == Self.cacheLimit { cache.removeValue(forKey: cacheOrder.removeFirst()) }
            cache[id] = image
            cacheOrder.append(id)
            onAvailabilityChange?(id)
        }
        loads[id] = load
        return load
    }

    @concurrent private static func loadThumbnail(_ id: ItemID, from store: HistoryStore) async -> CGImage? {
        guard let png = try? await store.thumbnail(of: id), !Task.isCancelled,
              let source = CGImageSourceCreateWithData(png as CFData, nil) else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        return CGImageSourceCreateImageAtIndex(source, 0, options)
    }

    private func startPrewarm() {
        guard !sharing, let store else { return }
        prewarm = Task(priority: .utility) { [weak self] in
            guard !Task.isCancelled, let ids = try? await store.recentThumbnailIDs(limit: 30) else { return }
            for id in ids {
                guard !Task.isCancelled else { return }
                await self?.request(id)?.value
            }
        }
    }

    func scheduleBackfill() {
        guard let store else { return }
        guard backfill == nil else {
            backfillRequested = true
            return
        }
        backfill = Task.detached(priority: .background) { [weak self] in
            var cursor: HistoryStore.ThumbnailCandidate?
            while !Task.isCancelled,
                  let batch = try? await store.imagesMissingThumbnails(limit: 32, after: cursor),
                  let last = batch.last {
                for candidate in batch {
                    if Task.isCancelled { break }
                    let id = candidate.id
                    if let png = try? await store.imageDataForThumbnail(of: id), !Task.isCancelled,
                       let thumbnail = ImageThumbnail.make(from: png),
                       (try? await store.saveThumbnail(thumbnail, for: id)) == true {
                        await self?.thumbnailStored(id, in: store)
                    }
                    await Task.yield()
                }
                cursor = last
            }
            guard !Task.isCancelled else { return }
            await self?.backfillFinished(in: store)
        }
    }

    func thumbnailStored(_ id: ItemID, in store: HistoryStore) {
        guard self.store === store, cache[id] == nil else { return }
        // Any pending read might have observed the old NULL before the write committed.
        invalidate(id)
        onAvailabilityChange?(id)
    }

    private func backfillFinished(in store: HistoryStore) {
        guard self.store === store else { return }
        backfill = nil
        if backfillRequested {
            backfillRequested = false
            scheduleBackfill()
        }
    }
}
