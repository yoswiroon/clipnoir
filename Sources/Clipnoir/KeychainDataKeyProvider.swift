import Foundation
import CryptoKit
import Security
import ClipnoirCore
import OSLog

struct KeychainDataKeyProvider: DataKeyProvider {
    private struct Record: Codable {
        let enclave: Data
        let envelope: KeyWrapping.Envelope
    }
    struct StatusError: Error { let status: OSStatus }
    private static let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "keystore")
    private static func storeError(_ error: StatusError) -> HistoryStoreError {
        logger.error("Keychain status=\(error.status, privacy: .public)")
        return HistoryStoreError.keychainFailure(for: error.status) ?? .keyUnusable
    }

    private static func enclaveStatus(_ error: any Error) -> StatusError {
        let detail = error as NSError
        if detail.domain == NSOSStatusErrorDomain, let status = OSStatus(exactly: detail.code) {
            return StatusError(status: status)
        }
        if detail.domain == NSPOSIXErrorDomain, detail.code == Int(POSIXErrorCode.ETIMEDOUT.rawValue) {
            return StatusError(status: 100060)
        }
        return StatusError(status: errSecDecode)
    }
    private func query(_ account: String) -> [String: Any] {
        // Legacy login Keychain, matching M0. Its default ACL trusts the creating app.
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "io.github.yoswiroon.clipnoir.datakey",
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }
    private func load(_ account: String) throws -> Data? {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw StatusError(status: status) }
        guard let data = result as? Data else { throw StatusError(status: errSecDecode) }
        return data
    }
    private func read(path: inout String) throws -> SymmetricKey? {
        path = "se"
        if let data = try load("v1") {
            do {
                let record = try JSONDecoder().decode(Record.self, from: data)
                let enclave = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: record.enclave)
                let key = try KeyWrapping.unwrap(record.envelope) { try enclave.sharedSecretFromKeyAgreement(with: $0) }
                guard key.bitCount == 256 else { throw StatusError(status: errSecDecode) }
                return key
            } catch let error as StatusError { throw error }
            catch { throw Self.enclaveStatus(error) }
        }
        path = "fallback"
        if let data = try load("v1-fallback") {
            guard data.count == 32 else { throw StatusError(status: errSecDecode) }
            return SymmetricKey(data: data)
        }
        path = "none"
        return nil
    }
    func existingKey() throws -> SymmetricKey? {
        var path = "none"
        do { return try read(path: &path) }
        catch let error as StatusError { throw Self.storeError(error) }
    }
    func createKey() throws -> SymmetricKey {
        do { return try createKeyRecord() }
        catch let error as StatusError { throw Self.storeError(error) }
    }
    private func createKeyRecord() throws -> SymmetricKey {
        // Check both accounts, including malformed records. Never replace an existing item.
        if try load("v1") != nil { throw StatusError(status: errSecDuplicateItem) }
        if try load("v1-fallback") != nil { throw StatusError(status: errSecDuplicateItem) }
        let key = SymmetricKey(size: .bits256)
        let useEnclave = SecureEnclave.isAvailable
        let data: Data
        if useEnclave {
            do {
                let enclave = try SecureEnclave.P256.KeyAgreement.PrivateKey()
                data = try JSONEncoder().encode(Record(enclave: enclave.dataRepresentation,
                    envelope: KeyWrapping.wrap(key, for: enclave.publicKey)))
            } catch { throw Self.enclaveStatus(error) }
        } else { data = key.withUnsafeBytes { Data($0) } }
        var q = query(useEnclave ? "v1" : "v1-fallback")
        q[kSecValueData as String] = data
        let status = SecItemAdd(q as CFDictionary, nil)
        guard status == errSecSuccess else { throw StatusError(status: status) }
        return key
    }
    func deleteKey() throws {
        var failure: OSStatus?
        for account in ["v1", "v1-fallback"] {
            let status = SecItemDelete(query(account) as CFDictionary)
            if status != errSecSuccess && status != errSecItemNotFound { failure = status }
        }
        if let failure { throw Self.storeError(StatusError(status: failure)) }
    }
    static func run(_ action: String) -> Int32 {
        let provider = Self()
        var path = "none"
        do {
            var key = try provider.read(path: &path)
            if action == "ensure", key == nil {
                _ = try provider.createKeyRecord()
                key = try provider.read(path: &path)
            }
            let fingerprint = key.map {
                HMAC<SHA256>.authenticationCode(for: Data("clipnoir-fp".utf8), using: $0)
                    .prefix(8).map { String(format: "%02x", $0) }.joined()
            } ?? "none"
            print("se_available=\(SecureEnclave.isAvailable) path=\(path) status=0 fingerprint=\(fingerprint)")
            return 0
        } catch {
            let status = (error as? StatusError)?.status ?? errSecDecode
            print("se_available=\(SecureEnclave.isAvailable) path=\(path) status=\(status) fingerprint=none")
            return 1
        }
    }
}
