import CryptoKit
import Foundation

public protocol DataKeyProvider: Sendable {
    func existingKey() throws -> SymmetricKey?
    func createKey() throws -> SymmetricKey
    func deleteKey() throws
}

public struct ItemCipher: Sendable {
    private let key: SymmetricKey
    private let dedupe: SymmetricKey
    private let blob: SymmetricKey
    private let check: SymmetricKey
    public init(key: SymmetricKey) throws {
        guard key.bitCount == 256 else { throw HistoryStoreError.keyUnusable }
        self.key = key
        func derive(_ purpose: String) -> SymmetricKey {
            HKDF<SHA256>.deriveKey(inputKeyMaterial: key, salt: Data(),
                info: Data("io.github.yoswiroon.clipnoir.\(purpose).v1".utf8), outputByteCount: 32)
        }
        dedupe = derive("dedupe"); blob = derive("blob-name"); check = derive("key-check")
    }
    private func aad(_ id: ItemID, _ field: String) -> Data {
        Data("v1\0\(id.uuidString.lowercased())\0\(field)".utf8)
    }
    public func seal(_ data: Data, itemID: ItemID, field: String) throws -> Data {
        try AES.GCM.seal(data, using: key, authenticating: aad(itemID, field)).combined!
    }
    public func open(_ sealed: Data, itemID: ItemID, field: String) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key, authenticating: aad(itemID, field))
    }
    public func dedupeKey(primary: Representation) -> Data {
        var hmac = HMAC<SHA256>(key: dedupe)
        hmac.update(data: Data(primary.type.utf8)); hmac.update(data: Data([0])); hmac.update(data: primary.data)
        return Data(hmac.finalize())
    }
    public func blobName(itemID: ItemID, ordinal: Int) -> String {
        HMAC<SHA256>.authenticationCode(for: Data("v1\0\(itemID.uuidString.lowercased())\0\(ordinal)".utf8), using: blob)
            .map { String(format: "%02x", $0) }.joined()
    }
    public var keyCheck: Data {
        Data(HMAC<SHA256>.authenticationCode(for: Data("clipnoir-key-check-v1".utf8), using: check))
    }
    public func matchesKeyCheck(_ value: Data) -> Bool {
        HMAC<SHA256>.isValidAuthenticationCode(value, authenticating: Data("clipnoir-key-check-v1".utf8), using: check)
    }
}
