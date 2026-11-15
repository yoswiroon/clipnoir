import Foundation
import CryptoKit

public enum KeyWrapping {
    public struct Envelope: Codable, Sendable {
        public var ephemeralPublicKey: Data
        public var sealedBox: Data
    }
    private static let info = Data("io.github.yoswiroon.clipnoir.datakey.v1".utf8)
    public static func wrap(_ dataKey: SymmetricKey, for recipient: P256.KeyAgreement.PublicKey) throws -> Envelope {
        let ephemeral = P256.KeyAgreement.PrivateKey()
        let shared = try ephemeral.sharedSecretFromKeyAgreement(with: recipient)
        let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: info, outputByteCount: 32)
        let box = try AES.GCM.seal(dataKey.withUnsafeBytes { Data($0) }, using: key)
        return Envelope(ephemeralPublicKey: ephemeral.publicKey.rawRepresentation, sealedBox: box.combined!)
    }
    public static func unwrap(_ envelope: Envelope, agreement: (P256.KeyAgreement.PublicKey) throws -> SharedSecret) throws -> SymmetricKey {
        let shared = try agreement(P256.KeyAgreement.PublicKey(rawRepresentation: envelope.ephemeralPublicKey))
        let key = shared.hkdfDerivedSymmetricKey(using: SHA256.self, salt: Data(), sharedInfo: info, outputByteCount: 32)
        return SymmetricKey(data: try AES.GCM.open(AES.GCM.SealedBox(combined: envelope.sealedBox), using: key))
    }
}
