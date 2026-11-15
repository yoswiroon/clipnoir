import Foundation
import CryptoKit
import Security
import ClipnoirCore

@MainActor
enum KeyStoreSpike {
    private struct Record: Codable {
        let enclave: Data
        let envelope: KeyWrapping.Envelope
    }
    private struct StatusError: Error { let status: OSStatus }
    private static func query(_ account: String) -> [String: Any] {
        // Deliberately omit kSecUseDataProtectionKeychain: legacy login Keychain.
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "io.github.yoswiroon.clipnoir.datakey",
         kSecAttrAccount as String: account,
         kSecAttrSynchronizable as String: false]
    }
    private static func load(_ account: String) throws -> Data {
        var q = query(account)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(q as CFDictionary, &result)
        guard status == errSecSuccess else { throw StatusError(status: status) }
        guard let data = result as? Data else { throw StatusError(status: errSecDecode) }
        return data
    }
    static func run(_ action: String) -> Int32 {
        var path = action == "create-fallback" ? "fallback" : "se"
        do {
            var fingerprint: String?
            switch action {
            case "delete":
                path = "both"
                var failure: OSStatus?
                for account in ["v1", "v1-fallback"] {
                    let status = SecItemDelete(query(account) as CFDictionary)
                    if status != errSecSuccess && status != errSecItemNotFound { failure = status }
                }
                if let failure { throw StatusError(status: failure) }
            case "create", "create-fallback":
                let dataKey = SymmetricKey(size: .bits256)
                let data: Data
                if action == "create" {
                    guard SecureEnclave.isAvailable else { throw StatusError(status: errSecUnimplemented) }
                    let enclave = try SecureEnclave.P256.KeyAgreement.PrivateKey()
                    data = try JSONEncoder().encode(Record(enclave: enclave.dataRepresentation, envelope: KeyWrapping.wrap(dataKey, for: enclave.publicKey)))
                } else { data = dataKey.withUnsafeBytes { Data($0) } }
                var q = query(action == "create" ? "v1" : "v1-fallback")
                q[kSecValueData as String] = data
                let status = SecItemAdd(q as CFDictionary, nil)
                guard status == errSecSuccess else { throw StatusError(status: status) }
            default:
                let key: SymmetricKey
                do {
                    let record = try JSONDecoder().decode(Record.self, from: load("v1"))
                    let enclave = try SecureEnclave.P256.KeyAgreement.PrivateKey(dataRepresentation: record.enclave)
                    key = try KeyWrapping.unwrap(record.envelope) { try enclave.sharedSecretFromKeyAgreement(with: $0) }
                } catch let error as StatusError where error.status == errSecItemNotFound {
                    path = "fallback"
                    let data = try load("v1-fallback")
                    guard data.count == 32 else { throw StatusError(status: errSecDecode) }
                    key = SymmetricKey(data: data)
                }
                fingerprint = HMAC<SHA256>.authenticationCode(for: Data("clipnoir-fp".utf8), using: key).prefix(8).map { String(format: "%02x", $0) }.joined()
            }
            print("se_available=\(SecureEnclave.isAvailable) path=\(path) status=0" + (fingerprint.map { " fingerprint=\($0)" } ?? ""))
            return 0
        } catch {
            // Error types/codes only: never interpolate arbitrary descriptions carrying data.
            let status: String
            if let failure = error as? StatusError { status = String(failure.status) }
            else if let crypto = error as? CryptoKitError {
                status = String(describing: crypto).replacingOccurrences(of: " ", with: "_")
            } else { status = "\(String(reflecting: type(of: error))):\((error as NSError).code)" }
            print("se_available=\(SecureEnclave.isAvailable) path=\(path) status=\(status)")
            return 1
        }
    }
}
