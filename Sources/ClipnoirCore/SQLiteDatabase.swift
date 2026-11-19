import Foundation
import SQLite3

public enum HistoryStoreError: Error, Sendable, Equatable {
    case keyMissing, keyUnavailable, keyUnusable, keyMismatch, unsupportedSchema
    case invalidItem, itemTooLarge, itemNotFound, corruptRow, closed
    case pinLimit, invalidPinMove
    case sqlite(operation: String, code: Int32)
    case io(operation: String, code: Int)
}

// Confined to its owning HistoryStore actor after open; statements never escape a call.
final class SQLiteDatabase {
    private var handle: OpaquePointer?
    init(url: URL, readOnly: Bool = false) throws {
        let code = sqlite3_open_v2(url.path, &handle, (readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE) | SQLITE_OPEN_FULLMUTEX, nil)
        guard code == SQLITE_OK else {
            sqlite3_close(handle); handle = nil
            throw HistoryStoreError.sqlite(operation: "open", code: code)
        }
    }
    deinit { sqlite3_close(handle) }
    func close() throws {
        guard let handle else { return }
        let code = sqlite3_close(handle)
        guard code == SQLITE_OK else { throw HistoryStoreError.sqlite(operation: "close", code: code) }
        self.handle = nil
    }
    enum Value {
        case text(String), blob(Data), integer(Int), real(Double), null
        static func optional(_ value: String?) -> Self { value.map(Self.text) ?? .null }
        static func optional(_ value: Int?) -> Self { value.map(Self.integer) ?? .null }
        static func date(_ value: Date?) -> Self { value.map { .real($0.timeIntervalSince1970) } ?? .null }
    }
    func query<T>(_ sql: String, _ values: [Value] = [], operation: String,
                  row: (OpaquePointer) throws -> T) throws -> [T] {
        guard let handle else { throw HistoryStoreError.closed }
        var statement: OpaquePointer?
        let prepared = sqlite3_prepare_v2(handle, sql, -1, &statement, nil)
        guard prepared == SQLITE_OK, let statement else {
            throw HistoryStoreError.sqlite(operation: operation, code: prepared)
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, value) in values.enumerated() {
            let index = Int32(offset + 1)
            let code: Int32
            switch value {
            case .text(let text): code = text.withCString { sqlite3_bind_text(statement, index, $0, Int32(text.utf8.count), transient) }
            case .blob(let data):
                if data.isEmpty { code = sqlite3_bind_zeroblob(statement, index, 0) }
                else { code = data.withUnsafeBytes { sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), transient) } }
            case .integer(let number): code = sqlite3_bind_int64(statement, index, Int64(number))
            case .real(let number): code = sqlite3_bind_double(statement, index, number)
            case .null: code = sqlite3_bind_null(statement, index)
            }
            guard code == SQLITE_OK else { throw HistoryStoreError.sqlite(operation: operation, code: code) }
        }
        var result: [T] = []
        while true {
            let code = sqlite3_step(statement)
            if code == SQLITE_DONE { return result }
            guard code == SQLITE_ROW else { throw HistoryStoreError.sqlite(operation: operation, code: code) }
            result.append(try row(statement))
        }
    }
    func execute(_ sql: String, _ values: [Value] = [], operation: String) throws {
        let _: [Int] = try query(sql, values, operation: operation) { _ in 0 }
    }
    func transaction<T>(_ body: () throws -> T) throws -> T {
        try execute("BEGIN IMMEDIATE", operation: "begin")
        do {
            let result = try body()
            try execute("COMMIT", operation: "commit")
            return result
        } catch {
            try? execute("ROLLBACK", operation: "rollback")
            throw error
        }
    }
    static func text(_ row: OpaquePointer, _ column: Int32) -> String? {
        guard let pointer = sqlite3_column_text(row, column) else { return nil }
        let data = Data(bytes: pointer, count: Int(sqlite3_column_bytes(row, column)))
        return String(data: data, encoding: .utf8)
    }
    static func blob(_ row: OpaquePointer, _ column: Int32) -> Data {
        guard let pointer = sqlite3_column_blob(row, column) else { return Data() }
        return Data(bytes: pointer, count: Int(sqlite3_column_bytes(row, column)))
    }
    static func int(_ row: OpaquePointer, _ column: Int32) -> Int { Int(sqlite3_column_int64(row, column)) }
    static func optionalInt(_ row: OpaquePointer, _ column: Int32) -> Int? {
        sqlite3_column_type(row, column) == SQLITE_NULL ? nil : int(row, column)
    }
    static func date(_ row: OpaquePointer, _ column: Int32) -> Date {
        Date(timeIntervalSince1970: sqlite3_column_double(row, column))
    }
}
