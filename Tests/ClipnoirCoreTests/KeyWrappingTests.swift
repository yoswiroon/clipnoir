import CryptoKit
import Foundation
import Testing
@testable import ClipnoirCore

@Test func wrappingRoundTrip() throws {
    let recipient = P256.KeyAgreement.PrivateKey()
    let key = SymmetricKey(size: .bits256)
    let wrapped = try KeyWrapping.wrap(key, for: recipient.publicKey)
    let restored = try KeyWrapping.unwrap(wrapped) { try recipient.sharedSecretFromKeyAgreement(with: $0) }
    // Compare authentication codes so test failures never expose key bytes.
    #expect(HMAC<SHA256>.authenticationCode(for: Data(), using: key) == HMAC<SHA256>.authenticationCode(for: Data(), using: restored))
}
@Test func wrappingWrongKeyFails() throws {
    let recipient = P256.KeyAgreement.PrivateKey()
    let other = P256.KeyAgreement.PrivateKey()
    let wrapped = try KeyWrapping.wrap(SymmetricKey(size: .bits256), for: recipient.publicKey)
    #expect(throws: (any Error).self) {
        _ = try KeyWrapping.unwrap(wrapped) { try other.sharedSecretFromKeyAgreement(with: $0) }
    }
}
@Test func wrappingTamperingFails() throws {
    let recipient = P256.KeyAgreement.PrivateKey()
    var wrapped = try KeyWrapping.wrap(SymmetricKey(size: .bits256), for: recipient.publicKey)
    wrapped.sealedBox[wrapped.sealedBox.count / 2] ^= 1
    #expect(throws: (any Error).self) {
        _ = try KeyWrapping.unwrap(wrapped) { try recipient.sharedSecretFromKeyAgreement(with: $0) }
    }
}
