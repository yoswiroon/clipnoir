import Foundation
import Darwin

public enum TypeFilter: Int, CaseIterable, Sendable {
    case all, text, images, files, secrets
    public var next: Self { Self(rawValue: (rawValue + 1) % Self.allCases.count)! }
    public var previous: Self { Self(rawValue: (rawValue + Self.allCases.count - 1) % Self.allCases.count)! }
    fileprivate func matches(_ entry: IndexEntry) -> Bool {
        switch self {
        case .all: true
        case .text: entry.kind == .text
        case .images: entry.kind == .image
        case .files: entry.kind == .file
        case .secrets: entry.isSecret
        }
    }
}
public struct SearchResults: Sendable {
    public let pinned: [IndexEntry]
    public let history: [IndexEntry]
}
public struct HistoryIndex: Sendable {
    private struct IndexedEntry: Sendable {
        var entry: IndexEntry
        let searchKey: [UInt8]
        let metadataOffset: Int
        let firstLine: String?

        init(_ entry: IndexEntry) {
            let metadata = [entry.label, entry.sourceApp.name].compactMap { $0 }.map(HistoryIndex.fold).joined(separator: "\0")
            let content = entry.isSecret ? "" : HistoryIndex.fold(entry.preview) + "\0" + HistoryIndex.fold(entry.searchText) + "\0"
            // The stored display preview folds line breaks into spaces. Keep the first line of multiline text for VoiceOver.
            firstLine = !entry.isSecret && entry.kind == .text && entry.searchText.contains(where: \.isNewline)
                ? RowAccessibilityText.firstLine(entry.searchText) : nil
            metadataOffset = content.utf8.count
            searchKey = Array((content + metadata).utf8)
            var compactEntry = entry
            compactEntry.searchText = ""
            if entry.isSecret { compactEntry.preview = "" }
            self.entry = compactEntry
        }
    }
    private var entries: [ItemID: IndexedEntry]
    private var unindexedUnpinnedIDs: Set<ItemID>

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive], locale: nil).precomposedStringWithCanonicalMapping
    }

    public init(entries: [IndexEntry] = [], unindexedUnpinnedIDs: Set<ItemID> = []) {
        self.entries = [:]
        self.unindexedUnpinnedIDs = unindexedUnpinnedIDs
        self.entries.reserveCapacity(entries.count)
        for entry in entries { update(entry) }
    }
    public mutating func apply(_ result: AddResult) {
        update(result.entry)
        remove(result.prunedIDs)
    }
    /// Supply the complete entry (including searchText), e.g. from HistoryStore.
    /// Search results omit raw searchText and cannot reconstruct it for an update.
    public mutating func update(_ entry: IndexEntry) {
        unindexedUnpinnedIDs.remove(entry.id)
        let previous = entries.updateValue(IndexedEntry(entry), forKey: entry.id)
        if !entry.isPinned, let order = previous?.entry.pinOrder { closePinGaps([order]) }
    }
    public mutating func update(_ changed: [IndexEntry]) {
        for entry in changed { update(entry) }
    }
    public mutating func updateDeadline(_ deadline: SecretDeadline) {
        entries[deadline.id]?.entry.expiresAt = deadline.expiresAt
    }
    public mutating func remove(_ ids: [ItemID]) {
        unindexedUnpinnedIDs.subtract(ids)
        var removedOrders: [Int] = []
        for id in ids {
            if let order = entries.removeValue(forKey: id)?.entry.pinOrder { removedOrders.append(order) }
        }
        closePinGaps(removedOrders)
    }
    private mutating func closePinGaps(_ removedOrders: [Int]) {
        guard !removedOrders.isEmpty else { return }
        for id in entries.keys {
            guard let order = entries[id]?.entry.pinOrder else { continue }
            let shift = removedOrders.count { $0 < order }
            if shift > 0 { entries[id]?.entry.pinOrder = order - shift }
        }
    }
    public func entry(for id: ItemID) -> IndexEntry? { entries[id]?.entry }
    public func accessibilityFirstLine(for id: ItemID) -> String? { entries[id]?.firstLine }
    public var count: Int { entries.count }
    public var nextSecretExpiry: Date? {
        entries.values.lazy.map(\.entry).filter { $0.isSecret && !$0.isPinned }.compactMap(\.expiresAt).min()
    }
    public var hasUnpinnedItems: Bool { !unindexedUnpinnedIDs.isEmpty || entries.values.contains { !$0.entry.isPinned } }
    public var secretCount: Int { entries.values.count { $0.entry.isSecret } }

    public func results(query: String = "", filter: TypeFilter = .all, metadataOnly: Bool = false) -> SearchResults {
        let needle = Array(Self.fold(query.trimmingCharacters(in: .whitespacesAndNewlines)).utf8)
        // NUL is the field boundary. Reject it in queries so even a supplied separator
        // cannot turn a field suffix and the next field's prefix into a match.
        guard !needle.contains(0) else { return SearchResults(pinned: [], history: []) }
        let matches: [IndexEntry] = needle.withUnsafeBytes { queryBytes in
            entries.values.compactMap { indexed in
                guard filter.matches(indexed.entry) else { return nil }
                if needle.isEmpty { return indexed.entry }
                let found = indexed.searchKey.withUnsafeBytes { keyBytes in
                    let offset = metadataOnly ? indexed.metadataOffset : 0
                    let length = keyBytes.count - offset
                    guard length >= queryBytes.count else { return false }
                    return memmem(keyBytes.baseAddress!.advanced(by: offset), length,
                                  queryBytes.baseAddress!, queryBytes.count) != nil
                }
                return found ? indexed.entry : nil
            }
        }
        func newer(_ lhs: IndexEntry, _ rhs: IndexEntry) -> Bool {
            if lhs.lastUsedAt != rhs.lastUsedAt { return lhs.lastUsedAt > rhs.lastUsedAt }
            if lhs.createdAt != rhs.createdAt { return lhs.createdAt > rhs.createdAt }
            return lhs.id.uuidString < rhs.id.uuidString
        }
        return SearchResults(pinned: matches.filter(\.isPinned).sorted {
            if $0.pinOrder != $1.pinOrder { return ($0.pinOrder ?? Int.max) < ($1.pinOrder ?? Int.max) }
            return newer($0, $1)
        }, history: matches.filter { !$0.isPinned }.sorted(by: newer))
    }
}
