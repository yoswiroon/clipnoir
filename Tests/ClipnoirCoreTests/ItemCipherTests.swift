import CryptoKit
import Foundation
import Testing
@testable import ClipnoirCore

@Test func itemCipherAuthentication() throws {
    let cipher = try ItemCipher(key: SymmetricKey(size: .bits256))
    let id = ItemID()
    let original = Representation(type: "public.text", data: Data("cipher-fixture".utf8))
    let sealed = try cipher.seal(original.data, itemID: id, field: "preview")
    let opened = try cipher.open(sealed, itemID: id, field: "preview")
    expectSafe(sameContent([original], [Representation(type: original.type, data: opened)]))
    let second = try cipher.seal(original.data, itemID: id, field: "preview")
    expectSafe(sealed != second)
    var tampered = sealed
    tampered[tampered.count / 2] ^= 1
    #expect(throws: (any Error).self) { _ = try cipher.open(tampered, itemID: id, field: "preview") }
    #expect(throws: (any Error).self) { _ = try cipher.open(sealed, itemID: ItemID(), field: "preview") }
    #expect(throws: (any Error).self) { _ = try cipher.open(sealed, itemID: id, field: "label") }
    let type = try cipher.seal(Data(original.type.utf8), itemID: id, field: "rep-type:0")
    #expect(throws: (any Error).self) { _ = try cipher.open(type, itemID: id, field: "rep-type:1") }
    #expect(throws: (any Error).self) { _ = try cipher.open(type, itemID: id, field: "rep:0") }
    #expect(throws: HistoryStoreError.keyUnusable) { _ = try ItemCipher(key: SymmetricKey(size: .bits128)) }
}
@Test func derivedKeysAreSeparated() throws {
    let key = SymmetricKey(size: .bits256)
    let cipher = try ItemCipher(key: key)
    let copy = try ItemCipher(key: key)
    let other = try ItemCipher(key: SymmetricKey(size: .bits256))
    let primary = Representation(type: "public.text", data: Data("same-fixture".utf8))
    expectSafe(cipher.dedupeKey(primary: primary) == copy.dedupeKey(primary: primary))
    expectSafe(cipher.dedupeKey(primary: primary) != other.dedupeKey(primary: primary))
    expectSafe(cipher.dedupeKey(primary: primary) != cipher.dedupeKey(primary: Representation(type: "public.html", data: primary.data)))
    let id = ItemID()
    expectSafe(cipher.blobName(itemID: id, ordinal: 0) == copy.blobName(itemID: id, ordinal: 0))
    expectSafe(cipher.blobName(itemID: id, ordinal: 0) != cipher.blobName(itemID: ItemID(), ordinal: 0))
    expectSafe(cipher.blobName(itemID: id, ordinal: 0) != cipher.blobName(itemID: id, ordinal: 1))
    expectSafe(cipher.blobName(itemID: id, ordinal: 0) != other.blobName(itemID: id, ordinal: 0))
    expectSafe(cipher.matchesKeyCheck(copy.keyCheck))
    expectSafe(!cipher.matchesKeyCheck(other.keyCheck))
}
