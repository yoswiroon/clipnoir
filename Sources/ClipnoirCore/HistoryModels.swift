import Foundation

public typealias ItemID = UUID

public enum ClipKind: String, Sendable, Codable { case text, image, file }
public enum SecretSource: String, Sendable, Codable {
    case concealed, manual, appRule = "app-rule", pattern
}
public struct SourceApp: Sendable, Equatable {
    public var bundleID: String?
    public var name: String?
    public init(bundleID: String? = nil, name: String? = nil) {
        self.bundleID = bundleID; self.name = name
    }
}
public struct Representation: Sendable, Equatable {
    public var type: String
    public var data: Data
    public init(type: String, data: Data) { self.type = type; self.data = data }
}
public struct NewItem: Sendable {
    public var kind: ClipKind
    public var sourceApp: SourceApp
    public var representations: [Representation]
    public var preview: String
    public var searchText: String
    public var charCount: Int
    public var createdAt: Date
    public var isSecret: Bool
    public var secretSource: SecretSource?
    public var expiresAt: Date?
    public var fileCount: Int?
    public var thumbnail: Data?
    public init(kind: ClipKind, sourceApp: SourceApp = SourceApp(), representations: [Representation],
                preview: String, searchText: String, charCount: Int, createdAt: Date,
                isSecret: Bool = false, secretSource: SecretSource? = nil, expiresAt: Date? = nil, fileCount: Int? = nil,
                thumbnail: Data? = nil) {
        self.kind = kind; self.sourceApp = sourceApp; self.representations = representations
        self.preview = isSecret ? "" : preview; self.searchText = isSecret ? "" : searchText
        self.charCount = charCount; self.fileCount = fileCount
        self.thumbnail = kind == .image && !isSecret ? thumbnail : nil
        self.createdAt = createdAt; self.isSecret = isSecret; self.secretSource = secretSource; self.expiresAt = expiresAt
    }
}
public struct IndexEntry: Sendable, Equatable {
    public var id: ItemID
    public var kind: ClipKind
    public var createdAt: Date
    public var lastUsedAt: Date
    public var sourceApp: SourceApp
    public var isPinned: Bool
    public var pinOrder: Int?
    public var isSecret: Bool
    public var secretSource: SecretSource?
    public var expiresAt: Date?
    public var byteSize: Int
    public var charCount: Int
    public var fileCount: Int?
    public var label: String?
    public var preview: String
    /// Populated by HistoryStore; entries returned by HistoryIndex carry an empty
    /// searchText because the index retains only its normalized UTF-8 search key.
    public var searchText: String
    public init(id: ItemID, kind: ClipKind, createdAt: Date, lastUsedAt: Date,
                sourceApp: SourceApp = SourceApp(), isPinned: Bool = false, pinOrder: Int? = nil,
                isSecret: Bool = false, secretSource: SecretSource? = nil, expiresAt: Date? = nil,
                byteSize: Int, charCount: Int, label: String? = nil, preview: String, searchText: String, fileCount: Int? = nil) {
        self.id = id; self.kind = kind; self.createdAt = createdAt; self.lastUsedAt = lastUsedAt
        self.sourceApp = sourceApp; self.isPinned = isPinned; self.pinOrder = pinOrder
        self.isSecret = isSecret; self.secretSource = secretSource; self.expiresAt = expiresAt
        self.byteSize = byteSize; self.charCount = charCount; self.label = label
        self.fileCount = fileCount
        self.preview = preview; self.searchText = searchText
    }
}
public struct StoreLimits: Sendable {
    public var maxUnpinnedItems: Int
    public var maxTotalBytes: Int
    public init(maxUnpinnedItems: Int = 500, maxTotalBytes: Int = 1_073_741_824) {
        self.maxUnpinnedItems = maxUnpinnedItems; self.maxTotalBytes = maxTotalBytes
    }
}
public struct AddResult: Sendable {
    public let entry: IndexEntry
    public let prunedIDs: [ItemID]
}
public struct IndexLoadResult: Sendable {
    public let entries: [IndexEntry]
    public let undecryptableCount: Int
    public let unindexedUnpinnedIDs: Set<ItemID>
}
public struct StoreStats: Sendable, Equatable {
    public let itemCount: Int
    public let pinnedCount: Int
    public let totalBytes: Int
}

public struct SecretDeadline: Sendable {
    public let id: ItemID
    public let expiresAt: Date?
}

public struct HistoryStorageStats: Sendable, Equatable {
    public let items: Int
    public let pinned: Int
    public let secrets: Int
    public let blobs: Int
    public let bytes: Int

    public init(items: Int, pinned: Int, secrets: Int, blobs: Int, bytes: Int) {
        self.items = items
        self.pinned = pinned
        self.secrets = secrets
        self.blobs = blobs
        self.bytes = bytes
    }
}

/// Content-free diagnostics from one SQLite read snapshot.
public struct HistoryDiagnostics: Sendable {
    public let totals: StoreStats
    public let textCount: Int
    public let imageCount: Int
    public let fileCount: Int
    public let undecryptableCount: Int
    public let lastKind: ClipKind?
    public let lastRepresentationCount: Int
    public let lastCharacterCount: Int
}
