import Foundation
import CryptoKit
import SQLite3

public actor HistoryStore {
    private static let databaseName = "clipnoir.sqlite"
    private let db: SQLiteDatabase
    private let directory: URL
    private let cipher: ItemCipher
    private let indexColumns: String
    private let hasThumbnail: Bool
    private static let thumbnailField = "thumbnail"
    private static let thumbnailImages = "kind = 'image' AND is_secret = 0"
    private static let missingThumbnails = "\(thumbnailImages) AND thumbnail_sealed IS NULL"
    private var limits: StoreLimits
    public static let maximumItemBytes = 100_000_000
    public nonisolated let createdEmptyStore: Bool
    private init(db: sending SQLiteDatabase, directory: URL, cipher: ItemCipher, limits: StoreLimits,
                 hasFileCount: Bool = true, hasThumbnail: Bool = true, createdEmptyStore: Bool = false) {
        self.db = db; self.directory = directory; self.cipher = cipher; self.limits = limits
        self.createdEmptyStore = createdEmptyStore
        self.hasThumbnail = hasThumbnail
        indexColumns = Self.columns + (hasFileCount ? ", file_count" : ", NULL")
    }
    private static func itemTableColumns(_ db: SQLiteDatabase) throws -> [String] {
        try db.query("PRAGMA table_info(items)", operation: "schema") { SQLiteDatabase.text($0, 1) }.compactMap { $0 }
    }
    public static func defaultDirectory() -> URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Clipnoir", isDirectory: true)
    }
    public static func exists(in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(databaseName).path)
    }
    private static func io<T>(_ operation: String, _ body: () throws -> T) throws -> T {
        do { return try body() }
        catch { throw HistoryStoreError.io(operation: operation, code: (error as NSError).code) }
    }
    private static func prepareDirectory(_ directory: URL) throws {
        try io("directory") {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        }
    }
    private static func secureFiles(_ directory: URL) throws {
        try io("permissions") {
            for name in ["clipnoir.sqlite", "clipnoir.sqlite-wal", "clipnoir.sqlite-shm"] {
                let path = directory.appendingPathComponent(name).path
                if FileManager.default.fileExists(atPath: path) {
                    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path)
                }
            }
        }
    }
    private static func accessKey<T>(_ getKey: () throws -> T) throws -> T {
        do { return try getKey() }
        catch HistoryStoreError.keyUnavailable { throw HistoryStoreError.keyUnavailable }
        catch { throw HistoryStoreError.keyUnusable }
    }
    public static func open(directory: URL, keys: any DataKeyProvider, limits: StoreLimits = StoreLimits()) throws -> HistoryStore {
        guard limits.maxUnpinnedItems >= 0, limits.maxTotalBytes >= 0 else { throw HistoryStoreError.invalidItem }
        try prepareDirectory(directory)
        let url = directory.appendingPathComponent(databaseName)
        var createdDatabase = false
        if !FileManager.default.fileExists(atPath: url.path) {
            do {
                try Data().write(to: url, options: .withoutOverwriting)
                createdDatabase = true
            } catch CocoaError.fileWriteFileExists {
                // Another launch created the database after our existence check.
            } catch {
                throw HistoryStoreError.io(operation: "createDatabase", code: (error as NSError).code)
            }
        }
        try secureFiles(directory)
        let db = try SQLiteDatabase(url: url)
        try db.execute("PRAGMA busy_timeout = 5000", operation: "configure")
        let version = try db.query("PRAGMA user_version", operation: "version") { SQLiteDatabase.int($0, 0) }.first!
        guard version == 0 || version == 1 else { throw HistoryStoreError.unsupportedSchema }
        try db.execute("PRAGMA journal_mode = WAL", operation: "configure")
        try db.execute("PRAGMA foreign_keys = ON", operation: "configure")
        try db.execute("PRAGMA secure_delete = ON", operation: "configure")
        try db.transaction {
            for sql in schema { try db.execute(sql, operation: "schema") }
            let columns = try itemTableColumns(db)
            if !columns.contains("file_count") {
                try db.execute("ALTER TABLE items ADD COLUMN file_count INTEGER", operation: "schema")
            }
            if !columns.contains("secret_since") {
                try db.execute("ALTER TABLE items ADD COLUMN secret_since REAL", operation: "schema")
            }
            if !columns.contains("thumbnail_sealed") {
                try db.execute("ALTER TABLE items ADD COLUMN thumbnail_sealed BLOB", operation: "schema")
            }
            try db.execute("PRAGMA user_version = 1", operation: "schema")
            try db.execute("INSERT OR IGNORE INTO meta(name, value) VALUES ('schema_version', ?)", [.blob(Data("1".utf8))], operation: "schema")
        }
        let (cipher, initializedEmptyStore) = try db.transaction {
            let stored = try db.query("SELECT value FROM meta WHERE name = 'key_check'", operation: "keyCheck") { SQLiteDatabase.blob($0, 0) }.first
            let count = try db.query("SELECT count(*) FROM items", operation: "count") { SQLiteDatabase.int($0, 0) }.first!
            let existing = try accessKey { try keys.existingKey() }
            let key: SymmetricKey
            if let existing { key = existing }
            else {
                guard count == 0, stored == nil else { throw HistoryStoreError.keyMissing }
                key = try accessKey { try keys.createKey() }
            }
            let cipher = try ItemCipher(key: key)
            if let stored {
                guard cipher.matchesKeyCheck(stored) else { throw HistoryStoreError.keyMismatch }
            } else {
                // A populated v1 database without its check cannot safely establish key identity.
                guard count == 0 else { throw HistoryStoreError.keyMismatch }
                try db.execute("INSERT INTO meta(name, value) VALUES ('key_check', ?)", [.blob(cipher.keyCheck)], operation: "keyCheck")
            }
            return (cipher, stored == nil && count == 0)
        }
        try secureFiles(directory)
        let blobs = directory.appendingPathComponent("blobs", isDirectory: true)
        try prepareDirectory(blobs)
        // Keep cleanup under the SQLite write lock so another store cannot be writing a new blob.
        try db.transaction {
            let expected = Set(try db.query("SELECT item_id, ordinal FROM representations WHERE storage = 'blob'", operation: "blobReferences") { row in
                guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return cipher.blobName(itemID: id, ordinal: SQLiteDatabase.int(row, 1))
            })
            try io("orphanCleanup") {
                for file in try FileManager.default.contentsOfDirectory(at: blobs, includingPropertiesForKeys: nil) {
                    if !expected.contains(file.lastPathComponent) { try FileManager.default.removeItem(at: file) }
                    else { try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) }
                }
            }
        }
        return HistoryStore(db: db, directory: directory, cipher: cipher, limits: limits,
                            createdEmptyStore: createdDatabase && initializedEmptyStore)
    }
    /// Opens an existing v1 database without schema, key, permission or blob mutations.
    public static func openReadOnly(directory: URL, keys: any DataKeyProvider) throws -> HistoryStore {
        let db = try SQLiteDatabase(url: directory.appendingPathComponent(databaseName), readOnly: true)
        let version = try db.query("PRAGMA user_version", operation: "version") { SQLiteDatabase.int($0, 0) }.first
        guard version == 1 else { throw HistoryStoreError.unsupportedSchema }
        guard let existing = try accessKey({ try keys.existingKey() }) else { throw HistoryStoreError.keyMissing }
        let cipher = try ItemCipher(key: existing)
        let check = try db.query("SELECT value FROM meta WHERE name = 'key_check'", operation: "keyCheck") { SQLiteDatabase.blob($0, 0) }.first
        guard let check, cipher.matchesKeyCheck(check) else { throw HistoryStoreError.keyMismatch }
        let columns = try itemTableColumns(db)
        return HistoryStore(db: db, directory: directory, cipher: cipher, limits: StoreLimits(),
                            hasFileCount: columns.contains("file_count"), hasThumbnail: columns.contains("thumbnail_sealed"))
    }
    public func close() throws { try db.close() }
    /// Call only after closing all stores for this directory and obtaining user confirmation.
    public static func reset(directory: URL, keys: any DataKeyProvider) throws {
        try io("reset") {
            for name in ["clipnoir.sqlite", "clipnoir.sqlite-wal", "clipnoir.sqlite-shm", "blobs"] {
                let url = directory.appendingPathComponent(name)
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            }
        }
        try accessKey { try keys.deleteKey() }
    }
    @discardableResult public func setLimits(_ limits: StoreLimits) throws -> [ItemID] {
        guard limits.maxUnpinnedItems >= 0, limits.maxTotalBytes >= 0 else { throw HistoryStoreError.invalidItem }
        let previous = self.limits
        self.limits = limits
        var removed: [URL] = []
        do {
            let pruned = try db.transaction { try prune(removed: &removed) }
            cleanUpCommittedBlobs(removed)
            return pruned
        } catch {
            self.limits = previous
            throw error
        }
    }
    private static let columns = "id, kind, created_at, last_used_at, source_bundle_id, source_name, is_pinned, pin_order, is_secret, secret_source, expires_at, byte_size, char_count, label_sealed, preview_sealed, search_text_sealed"
    private func decode(_ row: OpaquePointer) throws -> IndexEntry {
        guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw),
              let kindRaw = SQLiteDatabase.text(row, 1), let kind = ClipKind(rawValue: kindRaw) else { throw HistoryStoreError.corruptRow }
        func string(_ column: Int32, _ field: String) throws -> String {
            let data = try cipher.open(SQLiteDatabase.blob(row, column), itemID: id, field: field)
            guard let result = String(data: data, encoding: .utf8) else { throw HistoryStoreError.corruptRow }
            return result
        }
        let label = sqlite3_column_type(row, 13) == SQLITE_NULL ? nil : try string(13, "label")
        let secret = SQLiteDatabase.int(row, 8) != 0
        return IndexEntry(id: id, kind: kind, createdAt: SQLiteDatabase.date(row, 2), lastUsedAt: SQLiteDatabase.date(row, 3),
            sourceApp: SourceApp(bundleID: SQLiteDatabase.text(row, 4), name: SQLiteDatabase.text(row, 5)),
            isPinned: SQLiteDatabase.int(row, 6) != 0, pinOrder: SQLiteDatabase.optionalInt(row, 7), isSecret: secret,
            secretSource: SQLiteDatabase.text(row, 9).flatMap(SecretSource.init(rawValue:)),
            expiresAt: sqlite3_column_type(row, 10) == SQLITE_NULL ? nil : SQLiteDatabase.date(row, 10),
            byteSize: SQLiteDatabase.int(row, 11), charCount: SQLiteDatabase.int(row, 12), label: label,
            preview: secret ? "" : try string(14, "preview"), searchText: secret ? "" : try string(15, "searchText"),
            fileCount: SQLiteDatabase.optionalInt(row, 16))
    }
    private func entry(_ id: ItemID) throws -> IndexEntry {
        guard let entry = try db.query("SELECT \(indexColumns) FROM items WHERE id = ?", [.text(id.uuidString.lowercased())], operation: "entry", row: decode).first else {
            throw HistoryStoreError.itemNotFound
        }
        return entry
    }
    public func loadIndex() throws -> IndexLoadResult {
        var unindexedUnpinnedIDs = Set<ItemID>()
        let rows: [IndexEntry?] = try db.query("SELECT \(indexColumns) FROM items ORDER BY id", operation: "loadIndex") { row in
            if let entry = try? decode(row) { return entry }
            if SQLiteDatabase.int(row, 6) == 0, let raw = SQLiteDatabase.text(row, 0), let id = ItemID(uuidString: raw) {
                unindexedUnpinnedIDs.insert(id)
            }
            return nil
        }
        let entries = rows.compactMap { $0 }
        return IndexLoadResult(entries: entries, undecryptableCount: rows.count - entries.count,
                               unindexedUnpinnedIDs: unindexedUnpinnedIDs)
    }
    public func stats() throws -> StoreStats {
        try db.query("SELECT count(*), coalesce(sum(is_pinned), 0), coalesce(sum(byte_size), 0) FROM items", operation: "stats") {
            StoreStats(itemCount: SQLiteDatabase.int($0, 0), pinnedCount: SQLiteDatabase.int($0, 1), totalBytes: SQLiteDatabase.int($0, 2))
        }.first!
    }
    public func storageStats() throws -> HistoryStorageStats {
        let counts = try db.query("SELECT count(*), coalesce(sum(is_pinned), 0), coalesce(sum(is_secret), 0) FROM items", operation: "storageStats") {
            (items: SQLiteDatabase.int($0, 0), pinned: SQLiteDatabase.int($0, 1), secrets: SQLiteDatabase.int($0, 2))
        }.first!
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        let files = try Self.io("storageStats") {
            try FileManager.default.contentsOfDirectory(at: directory.appendingPathComponent("blobs", isDirectory: true),
                                                        includingPropertiesForKeys: Array(keys))
        }
        var bytes = 0
        var blobs = 0
        let databaseFiles = ["clipnoir.sqlite", "clipnoir.sqlite-wal", "clipnoir.sqlite-shm"].map { directory.appendingPathComponent($0) }
        for (url, isBlob) in files.map({ ($0, true) }) + databaseFiles.map({ ($0, false) }) {
            guard let values = try? url.resourceValues(forKeys: keys), values.isRegularFile == true,
                  values.isSymbolicLink != true else { continue }
            bytes += values.fileSize ?? 0
            if isBlob { blobs += 1 }
        }
        return HistoryStorageStats(items: counts.items, pinned: counts.pinned, secrets: counts.secrets, blobs: blobs, bytes: bytes)
    }
    public func diagnostics() throws -> HistoryDiagnostics {
        // A deferred read transaction keeps all counters consistent with concurrent WAL writes.
        try db.execute("BEGIN", operation: "diagnostics")
        defer { try? db.execute("ROLLBACK", operation: "diagnostics") }
        let totals = try stats()
        let counts = try db.query("SELECT coalesce(sum(kind = 'text'), 0), coalesce(sum(kind = 'image'), 0), coalesce(sum(kind = 'file'), 0) FROM items", operation: "diagnostics") {
            (SQLiteDatabase.int($0, 0), SQLiteDatabase.int($0, 1), SQLiteDatabase.int($0, 2))
        }.first!
        let last = try db.query("SELECT kind, char_count, (SELECT count(*) FROM representations WHERE item_id = items.id) FROM items ORDER BY last_used_at DESC, created_at DESC, id LIMIT 1", operation: "diagnostics") {
            (SQLiteDatabase.text($0, 0).flatMap(ClipKind.init(rawValue:)), SQLiteDatabase.int($0, 1), SQLiteDatabase.int($0, 2))
        }.first
        return HistoryDiagnostics(totals: totals, textCount: counts.0, imageCount: counts.1, fileCount: counts.2,
            undecryptableCount: try loadIndex().undecryptableCount, lastKind: last?.0,
            lastRepresentationCount: last?.2 ?? 0, lastCharacterCount: last?.1 ?? 0)
    }
    public func markUsed(_ id: ItemID, now: Date) throws -> IndexEntry {
        guard now.timeIntervalSince1970.isFinite else { throw HistoryStoreError.invalidItem }
        return try db.transaction {
            try db.execute("UPDATE items SET last_used_at = ? WHERE id = ?", [.date(now), .text(id.uuidString.lowercased())], operation: "markUsed")
            return try entry(id)
        }
    }
    public func setPinned(_ id: ItemID, _ pinned: Bool, now: Date = Date(),
                          secretExpirySeconds: Int = SecretSettings.defaultExpirySeconds) throws -> IndexEntry {
        guard now.timeIntervalSince1970.isFinite else { throw HistoryStoreError.invalidItem }
        return try db.transaction {
            let current = try entry(id)
            guard current.isPinned != pinned else { return current }
            if pinned {
                try appendPin(current)
            } else {
                let expiry = current.isSecret ? SecretSettings.expiry(from: now, seconds: secretExpirySeconds) : nil
                try db.execute("UPDATE items SET is_pinned = 0, pin_order = NULL, expires_at = ?, secret_since = ? WHERE id = ?",
                    [.date(expiry), .date(current.isSecret ? now : nil), .text(id.uuidString.lowercased())], operation: "unpin")
                try closePinGap(after: current.pinOrder)
            }
            return try entry(id)
        }
    }
    private func appendPin(_ entry: IndexEntry) throws {
        let (bytes, nextOrder) = try db.query("""
            SELECT coalesce(sum(byte_size), 0), coalesce(max(pin_order), -1) + 1
            FROM items WHERE is_pinned = 1
            """, operation: "pinCapacity") { (SQLiteDatabase.int($0, 0), SQLiteDatabase.int($0, 1)) }.first!
        guard entry.byteSize <= limits.maxTotalBytes - bytes else { throw HistoryStoreError.pinLimit }
        try db.execute("UPDATE items SET is_pinned = 1, pin_order = ?, expires_at = NULL, secret_since = NULL WHERE id = ?",
            [.integer(nextOrder), .text(entry.id.uuidString.lowercased())], operation: "pin")
    }
    private func closePinGap(after order: Int?) throws {
        guard let order else { return }
        try db.execute("UPDATE items SET pin_order = pin_order - 1 WHERE is_pinned = 1 AND pin_order > ?",
            [.integer(order)], operation: "renumberPins")
    }
    /// Move to a zero-based position in the complete Pinned section.
    public func movePin(_ id: ItemID, to index: Int) throws -> [IndexEntry] {
        try db.transaction {
            var pins = try db.query("""
                SELECT \(indexColumns) FROM items WHERE is_pinned = 1 ORDER BY pin_order, id
                """, operation: "loadPins", row: decode)
            guard pins.indices.contains(index), let source = pins.firstIndex(where: { $0.id == id }) else {
                throw HistoryStoreError.invalidPinMove
            }
            let moved = pins.remove(at: source)
            pins.insert(moved, at: index)
            for position in pins.indices where pins[position].pinOrder != position {
                pins[position].pinOrder = position
                try db.execute("UPDATE items SET pin_order = ? WHERE id = ?",
                    [.integer(position), .text(pins[position].id.uuidString.lowercased())], operation: "movePin")
            }
            return pins
        }
    }
    public func setLabel(_ id: ItemID, label: String?) throws -> IndexEntry {
        let trimmed = label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let singleLine = String(trimmed.prefix(100).map { $0.isNewline ? " " : $0 })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return try db.transaction {
            let current = try entry(id)
            let sealed: SQLiteDatabase.Value
            if singleLine.isEmpty {
                sealed = .null
            } else {
                if !current.isPinned { try appendPin(current) }
                sealed = .blob(try cipher.seal(Data(singleLine.utf8), itemID: id, field: "label"))
            }
            try db.execute("UPDATE items SET label_sealed = ? WHERE id = ?",
                [sealed, .text(id.uuidString.lowercased())], operation: "setLabel")
            return try entry(id)
        }
    }
    public func setSecret(_ id: ItemID, _ secret: Bool, now: Date = Date(),
                          secretExpirySeconds: Int = SecretSettings.defaultExpirySeconds) throws -> IndexEntry {
        guard now.timeIntervalSince1970.isFinite else { throw HistoryStoreError.invalidItem }
        let key: SQLiteDatabase.Value = .text(id.uuidString.lowercased())
        return try db.transaction {
            guard let (storedKind, wasSecret, pinned, fileCount) = try db.query("SELECT kind, is_secret, is_pinned, file_count FROM items WHERE id = ?",
                [key], operation: "setSecret", row: { row in
                    (SQLiteDatabase.text(row, 0).flatMap(ClipKind.init(rawValue:)), SQLiteDatabase.int(row, 1) != 0,
                     SQLiteDatabase.int(row, 2) != 0, SQLiteDatabase.optionalInt(row, 3))
                }).first else { throw HistoryStoreError.itemNotFound }
            guard let kind = storedKind else { throw HistoryStoreError.corruptRow }
            if secret {
                let expiry = pinned ? nil : SecretSettings.expiry(from: now, seconds: secretExpirySeconds)
                var count = fileCount
                if kind == .file, count == nil {
                    count = try files(in: loadContent(id)).count
                }
                try writeSecretFields(id, source: .manual, expiresAt: expiry, since: pinned ? nil : now, fileCount: count)
            } else if wasSecret {
                let content = try loadContent(id)
                let plain = content.first { $0.type == CapturePolicy.plainType }.flatMap { String(data: $0.data, encoding: .utf8) }
                let png = content.first { $0.type == "public.png" }?.data ?? Data()
                let urls = kind == .file ? try files(in: content) : []
                let fields = CapturePolicy.previewFields(kind: kind, plainText: plain, primary: png, files: urls)
                let sealed = try sealPreviewFields(fields, id: id)
                try db.execute("""
                    UPDATE items SET is_secret = 0, secret_source = NULL, expires_at = NULL, secret_since = NULL,
                        preview_sealed = ?, search_text_sealed = ?, file_count = ? WHERE id = ?
                    """, sealed + [.optional(kind == .file ? urls.count : nil), key], operation: "setSecret")
            }
            return try entry(id)
        }
    }
    private func sealPreviewFields(_ fields: (String, String), id: ItemID) throws -> [SQLiteDatabase.Value] {
        [.blob(try cipher.seal(Data(String(fields.0.prefix(200)).utf8), itemID: id, field: "preview")),
         .blob(try cipher.seal(Data(String(fields.1.prefix(SecretPatterns.characterLimit)).utf8), itemID: id, field: "searchText"))]
    }
    private func writeSecretFields(_ id: ItemID, source: SecretSource?, expiresAt: Date?, since: Date?, fileCount: Int?) throws {
        let sealed = try sealPreviewFields(("", ""), id: id)
        try db.execute("""
            UPDATE items SET is_secret = 1, secret_source = ?, expires_at = ?, secret_since = ?,
                preview_sealed = ?, search_text_sealed = ?, file_count = coalesce(?, file_count), thumbnail_sealed = NULL WHERE id = ?
            """, [.optional(source?.rawValue), .date(expiresAt), .date(since)] + sealed +
            [.optional(fileCount), .text(id.uuidString.lowercased())], operation: "setSecret")
    }
    private func files(in content: [Representation]) throws -> [URL] {
        guard let data = content.first(where: { $0.type == CapturePolicy.fileType })?.data,
              let urls = try? PastePlan.fileURLs(data) else { throw HistoryStoreError.corruptRow }
        return urls
    }
    private func blobURL(_ id: ItemID, _ ordinal: Int) -> URL {
        directory.appendingPathComponent("blobs", isDirectory: true).appendingPathComponent(cipher.blobName(itemID: id, ordinal: ordinal))
    }
    private func blobURLs(_ id: ItemID) throws -> [URL] {
        try db.query("SELECT ordinal FROM representations WHERE item_id = ? AND storage = 'blob'", [.text(id.uuidString.lowercased())], operation: "blobReferences") {
            blobURL(id, SQLiteDatabase.int($0, 0))
        }
    }
    private func removeBlobs(_ urls: [URL]) throws {
        try Self.io("removeBlobs") {
            for url in urls where FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
        }
    }
    public func delete(_ id: ItemID) throws {
        let urls = try db.transaction {
            let key: SQLiteDatabase.Value = .text(id.uuidString.lowercased())
            let order = try db.query("SELECT pin_order FROM items WHERE id = ? AND is_pinned = 1",
                [key], operation: "delete") { SQLiteDatabase.optionalInt($0, 0) }.first ?? nil
            let urls = try blobURLs(id)
            try db.execute("DELETE FROM items WHERE id = ?", [key], operation: "delete")
            try closePinGap(after: order)
            return urls
        }
        cleanUpCommittedBlobs(urls)
    }
    public func clearUnpinned() throws -> [ItemID] {
        let (ids, urls) = try db.transaction {
            let ids = try db.query("SELECT id FROM items WHERE is_pinned = 0 ORDER BY id", operation: "clearUnpinned") { row in
                guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return id
            }
            let urls = try ids.flatMap { try blobURLs($0) }
            try db.execute("DELETE FROM items WHERE is_pinned = 0", operation: "clearUnpinned")
            return (ids, urls)
        }
        cleanUpCommittedBlobs(urls)
        return ids
    }
    public func updateSecretExpiry(previousSeconds: Int, seconds: Int) throws -> [SecretDeadline] {
        let filter = "is_secret = 1 AND is_pinned = 0"
        return try db.transaction {
            try db.execute("""
                UPDATE items SET secret_since = coalesce(secret_since, expires_at - ?, last_used_at)
                WHERE \(filter) AND secret_since IS NULL
                """, [.integer(previousSeconds)], operation: "updateExpiry")
            try db.execute("""
                UPDATE items SET expires_at = CASE WHEN ?1 > 0 THEN secret_since + ?1 ELSE NULL END
                WHERE \(filter) AND expires_at IS NOT CASE WHEN ?1 > 0 THEN secret_since + ?1 ELSE NULL END
                """, [.integer(seconds)], operation: "updateExpiry")
            return try db.query("SELECT id, expires_at FROM items WHERE \(filter)", operation: "updateExpiry") { row in
                guard let raw = SQLiteDatabase.text(row, 0), let id = ItemID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return SecretDeadline(id: id, expiresAt: sqlite3_column_type(row, 1) == SQLITE_NULL ? nil : SQLiteDatabase.date(row, 1))
            }
        }
    }
    public func deleteExpired(now: Date) throws -> [ItemID] {
        guard now.timeIntervalSince1970.isFinite else { throw HistoryStoreError.invalidItem }
        let (ids, urls) = try db.transaction {
            let predicate = "is_pinned = 0 AND is_secret = 1 AND expires_at <= ?"
            let values: [SQLiteDatabase.Value] = [.date(now)]
            let ids = try db.query("SELECT id FROM items WHERE \(predicate) ORDER BY id", values, operation: "deleteExpired") { row in
                guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return id
            }
            let urls = try ids.flatMap { try blobURLs($0) }
            if !ids.isEmpty {
                try db.execute("DELETE FROM items WHERE \(predicate)", values, operation: "deleteExpired")
            }
            return (ids, urls)
        }
        cleanUpCommittedBlobs(urls)
        return ids
    }
    private func cleanUpCommittedBlobs(_ urls: [URL]) {
        // Unlink only after commit so rollback never restores a reference to a missing blob.
        // An interrupted unlink leaves only ciphertext. Opening the store retries orphan cleanup.
        for url in urls { try? removeBlobs([url]) }
    }
    public func thumbnail(of id: ItemID) throws -> Data? {
        try Task.checkCancellation()
        guard hasThumbnail else { return nil }
        return try db.query("""
            SELECT thumbnail_sealed FROM items WHERE id = ? AND \(Self.thumbnailImages) AND thumbnail_sealed IS NOT NULL
            """, [.text(id.uuidString.lowercased())], operation: "readThumbnail") { row in
                try cipher.open(SQLiteDatabase.blob(row, 0), itemID: id, field: Self.thumbnailField)
            }.first
    }
    public func recentThumbnailIDs(limit: Int) throws -> [ItemID] {
        guard hasThumbnail, limit > 0 else { return [] }
        return try db.query("""
            SELECT id FROM items WHERE \(Self.thumbnailImages) AND thumbnail_sealed IS NOT NULL
            ORDER BY last_used_at DESC, created_at DESC, id LIMIT ?
            """, [.integer(limit)], operation: "recentThumbnails") {
                guard let raw = SQLiteDatabase.text($0, 0), let id = ItemID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return id
            }
    }
    public struct ThumbnailCandidate: Sendable {
        public let id: ItemID
        fileprivate let createdAt: Double
    }
    public func imagesMissingThumbnails(limit: Int, after: ThumbnailCandidate? = nil) throws -> [ThumbnailCandidate] {
        try Task.checkCancellation()
        guard hasThumbnail, limit > 0 else { return [] }
        // Creation time is stable while successful rows leave the result set.
        let cursor = after == nil ? "" : "AND (created_at, id) < (?, ?)"
        let values: [SQLiteDatabase.Value] = after.map { [.real($0.createdAt), .text($0.id.uuidString.lowercased())] } ?? []
        return try db.query("""
            SELECT id, created_at FROM items WHERE \(Self.missingThumbnails) \(cursor)
            ORDER BY created_at DESC, id DESC LIMIT ?
            """, values + [.integer(limit)], operation: "missingThumbnails") {
                guard let raw = SQLiteDatabase.text($0, 0), let id = ItemID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                return ThumbnailCandidate(id: id, createdAt: sqlite3_column_double($0, 1))
            }
    }
    public func imageDataForThumbnail(of id: ItemID) throws -> Data? {
        try Task.checkCancellation()
        guard hasThumbnail else { return nil }
        return try db.transaction {
            let eligible = try db.query("SELECT 1 FROM items WHERE id = ? AND \(Self.missingThumbnails)",
                [.text(id.uuidString.lowercased())], operation: "thumbnailSource") { _ in true }
            guard !eligible.isEmpty else { return nil }
            return try loadContent(id).first { $0.type == "public.png" }?.data
        }
    }
    @discardableResult
    public func saveThumbnail(_ png: Data, for id: ItemID) throws -> Bool {
        try Task.checkCancellation()
        guard hasThumbnail else { return false }
        let sealed = try cipher.seal(png, itemID: id, field: Self.thumbnailField)
        return try !db.query("""
            UPDATE items SET thumbnail_sealed = ? WHERE id = ? AND \(Self.missingThumbnails) RETURNING 1
            """, [.blob(sealed), .text(id.uuidString.lowercased())], operation: "saveThumbnail") { _ in true }.isEmpty
    }
    public func content(of id: ItemID, allowSecret: Bool = true) throws -> [Representation] {
        try Task.checkCancellation()
        // The write reservation prevents other connections deleting blobs during this read.
        return try db.transaction {
            let exists = try db.query("SELECT 1 FROM items WHERE id = ? AND (is_secret = 0 OR ? = 1)",
                [.text(id.uuidString.lowercased()), .integer(allowSecret ? 1 : 0)], operation: "content") { _ in true }
            guard !exists.isEmpty else { throw HistoryStoreError.itemNotFound }
            return try loadContent(id)
        }
    }
    private func loadContent(_ id: ItemID) throws -> [Representation] {
        try db.query("SELECT ordinal, type_sealed, storage, data_sealed, byte_size FROM representations WHERE item_id = ? ORDER BY ordinal",
            [.text(id.uuidString.lowercased())], operation: "content") { row in
                try Task.checkCancellation()
                let ordinal = SQLiteDatabase.int(row, 0)
                let typeData = try cipher.open(SQLiteDatabase.blob(row, 1), itemID: id, field: "rep-type:\(ordinal)")
                guard let type = String(data: typeData, encoding: .utf8) else { throw HistoryStoreError.corruptRow }
                let sealed = SQLiteDatabase.text(row, 2) == "blob" ?
                    try Self.io("readBlob") { try Data(contentsOf: blobURL(id, ordinal)) } : SQLiteDatabase.blob(row, 3)
                try Task.checkCancellation()
                let data = try cipher.open(sealed, itemID: id, field: "rep:\(ordinal)")
                guard data.count == SQLiteDatabase.int(row, 4) else { throw HistoryStoreError.corruptRow }
                return Representation(type: type, data: data)
        }
    }
    public func add(_ item: NewItem, now: Date, secretExpirySeconds: Int = SecretSettings.defaultExpirySeconds) throws -> AddResult {
        guard let primary = item.representations.first, item.charCount >= 0,
              now.timeIntervalSince1970.isFinite, item.createdAt.timeIntervalSince1970.isFinite,
              item.expiresAt?.timeIntervalSince1970.isFinite != false,
              item.representations.allSatisfy({ !$0.type.isEmpty && !$0.type.utf8.contains(0) }) else { throw HistoryStoreError.invalidItem }
        var byteSize = 0
        for rep in item.representations {
            guard rep.data.count <= Self.maximumItemBytes - byteSize else { throw HistoryStoreError.itemTooLarge }
            byteSize += rep.data.count
        }
        let fileCount = item.kind == .file ? (item.fileCount ?? (try? files(in: item.representations).count)) : nil
        let thumbnail = item.kind == .image && !item.isSecret ? item.thumbnail : nil
        let dedupe = cipher.dedupeKey(primary: primary)
        var written: [URL] = []
        var removed: [URL] = []
        let result: AddResult
        do {
            result = try db.transaction {
                let existing = try db.query("SELECT id, is_secret, secret_source, is_pinned FROM items WHERE dedupe_key = ?",
                    [.blob(dedupe)], operation: "dedupe") { row in
                    guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
                    return (id, SQLiteDatabase.int(row, 1) != 0, SQLiteDatabase.text(row, 2).flatMap(SecretSource.init(rawValue:)),
                            SQLiteDatabase.int(row, 3) != 0)
                }.first
                if let (existing, wasSecret, priorSource, pinned) = existing {
                    try db.execute("UPDATE items SET last_used_at = ? WHERE id = ?", [.date(now), .text(existing.uuidString.lowercased())], operation: "dedupe")
                    if wasSecret || item.isSecret {
                        let expiry = pinned ? nil : SecretSettings.expiry(from: now, seconds: secretExpirySeconds)
                        // Keep the original classification if the item was already secret.
                        try writeSecretFields(existing, source: wasSecret ? priorSource : item.secretSource,
                                              expiresAt: expiry, since: pinned ? nil : now, fileCount: fileCount)
                    } else if let thumbnail {
                        try saveThumbnail(thumbnail, for: existing)
                    }
                    return AddResult(entry: try entry(existing), prunedIDs: [])
                }
                let id = ItemID()
                let fields = item.isSecret ? ("", "") : (item.preview, item.searchText)
                let sealed = try sealPreviewFields(fields, id: id)
                let sealedThumbnail: SQLiteDatabase.Value = try thumbnail.map {
                    .blob(try cipher.seal($0, itemID: id, field: Self.thumbnailField))
                } ?? .null
                let values: [SQLiteDatabase.Value] = [.text(id.uuidString.lowercased()), .text(item.kind.rawValue), .date(item.createdAt), .date(now),
                    .optional(item.sourceApp.bundleID), .optional(item.sourceApp.name), .integer(0), .null, .integer(item.isSecret ? 1 : 0),
                    .optional(item.isSecret ? item.secretSource?.rawValue : nil), .date(item.isSecret ? item.expiresAt : nil),
                    .integer(byteSize), .integer(item.charCount), .null] + sealed + [.optional(fileCount), .blob(dedupe)]
                let since = item.expiresAt.map { $0.addingTimeInterval(-Double(secretExpirySeconds)) } ?? item.createdAt
                try db.execute("INSERT INTO items (\(indexColumns), dedupe_key, secret_since, thumbnail_sealed) VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
                               values + [.date(item.isSecret ? since : nil), sealedThumbnail], operation: "insertItem")
                for (ordinal, rep) in item.representations.enumerated() {
                    let isBlob = item.kind == .image || rep.data.count > 65_536
                    let sealed = try cipher.seal(rep.data, itemID: id, field: "rep:\(ordinal)")
                    if isBlob {
                        let url = blobURL(id, ordinal)
                        try writeBlob(sealed, to: url)
                        written.append(url)
                    }
                    try db.execute("INSERT INTO representations(item_id, ordinal, byte_size, storage, type_sealed, data_sealed) VALUES (?,?,?,?,?,?)",
                        [.text(id.uuidString.lowercased()), .integer(ordinal), .integer(rep.data.count), .text(isBlob ? "blob" : "inline"),
                         .blob(try cipher.seal(Data(rep.type.utf8), itemID: id, field: "rep-type:\(ordinal)")), isBlob ? .null : .blob(sealed)], operation: "insertRepresentation")
                }
                let added = try entry(id)
                let pruned = try prune(removed: &removed)
                return AddResult(entry: added, prunedIDs: pruned)
            }
        } catch {
            try? removeBlobs(written)
            throw error
        }
        cleanUpCommittedBlobs(removed)
        return result
    }
    private func writeBlob(_ data: Data, to url: URL) throws {
        try Self.io("writeBlob") {
            let temporary = url.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
            guard FileManager.default.createFile(atPath: temporary.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
                throw HistoryStoreError.io(operation: "createBlob", code: 0)
            }
            defer { try? FileManager.default.removeItem(at: temporary) }
            let handle = try FileHandle(forWritingTo: temporary)
            do { try handle.write(contentsOf: data); try handle.synchronize(); try handle.close() }
            catch { try? handle.close(); throw error }
            try FileManager.default.moveItem(at: temporary, to: url)
        }
    }
    private func prune(removed: inout [URL]) throws -> [ItemID] {
        let stats = try stats()
        var count = stats.itemCount - stats.pinnedCount
        var bytes = stats.totalBytes
        guard count > limits.maxUnpinnedItems || bytes > limits.maxTotalBytes else { return [] }
        let candidates = try db.query("SELECT id, byte_size FROM items WHERE is_pinned = 0 ORDER BY last_used_at, created_at, id", operation: "pruneCandidates") { row in
            guard let raw = SQLiteDatabase.text(row, 0), let id = UUID(uuidString: raw) else { throw HistoryStoreError.corruptRow }
            return (id, SQLiteDatabase.int(row, 1))
        }
        var pruned: [ItemID] = []
        for (id, size) in candidates {
            if count <= limits.maxUnpinnedItems && bytes <= limits.maxTotalBytes { break }
            removed += try blobURLs(id)
            try db.execute("DELETE FROM items WHERE id = ?", [.text(id.uuidString.lowercased())], operation: "prune")
            count -= 1; bytes -= size; pruned.append(id)
        }
        return pruned
    }
    static let schema = [
        """
        CREATE TABLE IF NOT EXISTS items (
          id TEXT PRIMARY KEY NOT NULL, kind TEXT NOT NULL CHECK(kind IN ('text','image','file')),
          created_at REAL NOT NULL, last_used_at REAL NOT NULL,
          source_bundle_id TEXT, source_name TEXT,
          is_pinned INTEGER NOT NULL DEFAULT 0 CHECK(is_pinned IN (0,1)), pin_order INTEGER,
          is_secret INTEGER NOT NULL DEFAULT 0 CHECK(is_secret IN (0,1)), secret_source TEXT, expires_at REAL,
          byte_size INTEGER NOT NULL CHECK(byte_size >= 0), char_count INTEGER NOT NULL CHECK(char_count >= 0),
          label_sealed BLOB, preview_sealed BLOB NOT NULL, search_text_sealed BLOB NOT NULL, dedupe_key BLOB NOT NULL,
          file_count INTEGER, thumbnail_sealed BLOB
        )
        """,
        "CREATE UNIQUE INDEX IF NOT EXISTS items_dedupe ON items(dedupe_key)",
        """
        CREATE TABLE IF NOT EXISTS representations (
          item_id TEXT NOT NULL REFERENCES items(id) ON DELETE CASCADE,
          ordinal INTEGER NOT NULL CHECK(ordinal >= 0), byte_size INTEGER NOT NULL CHECK(byte_size >= 0),
          storage TEXT NOT NULL CHECK(storage IN ('inline','blob')), type_sealed BLOB NOT NULL, data_sealed BLOB,
          PRIMARY KEY(item_id, ordinal),
          CHECK((storage = 'inline' AND data_sealed IS NOT NULL) OR (storage = 'blob' AND data_sealed IS NULL))
        )
        """,
        "CREATE TABLE IF NOT EXISTS meta (name TEXT PRIMARY KEY NOT NULL, value BLOB NOT NULL)"
    ]
}

