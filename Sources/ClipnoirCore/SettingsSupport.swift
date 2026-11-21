import Foundation

public enum ShortcutAction: UInt32, CaseIterable, Codable, Sendable {
    case openPanel = 1, shareMode, pauseCapture, ignoreNext

    public var defaultBinding: ShortcutBinding? {
        switch self {
        case .openPanel: .init(keyCode: 8, modifiers: [.shift, .command])
        case .shareMode: .init(keyCode: 8, modifiers: [.control, .shift, .command])
        case .pauseCapture, .ignoreNext: nil
        }
    }
}

public struct ShortcutModifiers: OptionSet, Codable, Sendable, Hashable {
    public let rawValue: UInt32
    public init(rawValue: UInt32) { self.rawValue = rawValue }
    public static let command = Self(rawValue: 1 << 8)
    public static let shift = Self(rawValue: 1 << 9)
    public static let option = Self(rawValue: 1 << 11)
    public static let control = Self(rawValue: 1 << 12)
    public static let supported: Self = [.command, .shift, .option, .control]

    public var glyphs: [String] {
        [(Self.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
            .compactMap { contains($0.0) ? $0.1 : nil }
    }
}

public struct ShortcutBinding: Codable, Sendable, Hashable {
    public let keyCode: UInt16
    public let modifiers: ShortcutModifiers
    public init(keyCode: UInt16, modifiers: ShortcutModifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
    public static let launchFallback = Self(keyCode: 9, modifiers: [.option, .shift, .command])

    private static let functionCodes: [UInt16] = [
        122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90
    ]
    private static let namedKeys: [UInt16: String] = [
        36: "↩", 48: "⇥", 51: "⌫", 53: "⎋", 71: "⌧", 76: "⌤",
        115: "↖", 116: "⇞", 117: "⌦", 119: "↘", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
    private static let usKeys: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 10: "§",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2",
        20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8",
        29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J",
        39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".",
        50: "`", 65: ".", 67: "*", 69: "+", 75: "/", 78: "-", 81: "=", 82: "0", 83: "1",
        84: "2", 85: "3", 86: "4", 87: "5", 88: "6", 89: "7", 91: "8", 92: "9", 93: "¥", 94: "_"
    ]
    public var isRecordable: Bool {
        modifiers.isSubset(of: .supported) && keyCode < 128 &&
            (Self.functionCodes.contains(keyCode) ||
             !modifiers.intersection([.command, .control, .option]).isEmpty)
    }
    public func keyGlyph(layoutGlyph: String? = nil) -> String {
        if let index = Self.functionCodes.firstIndex(of: keyCode) { return "F\(index + 1)" }
        if let name = Self.namedKeys[keyCode] { return name }
        if keyCode == 49 { return String(localized: "Space", comment: "Spacebar shortcut key") }
        if keyCode == 114 { return String(localized: "Help", comment: "Help shortcut key") }
        if let layoutGlyph, !layoutGlyph.isEmpty {
            let uppercase = layoutGlyph.uppercased()
            return uppercase.count == layoutGlyph.count ? uppercase : layoutGlyph
        }
        return Self.usKeys[keyCode] ?? String(localized: "Key \(keyCode)", comment: "Fallback label for a physical key")
    }
    public func owner(in bindings: [ShortcutAction: Self], excluding action: ShortcutAction) -> ShortcutAction? {
        ShortcutAction.allCases.first { $0 != action && bindings[$0] == self }
    }
}

public enum SymbolicHotKeys {
    public static func enabled(in plist: [String: Any]) -> [ShortcutBinding: Int] {
        guard let entries = plist["AppleSymbolicHotKeys"] as? [String: Any] else { return [:] }
        var result: [ShortcutBinding: Int] = [:]
        for key in entries.keys.sorted() {
            guard let id = Int(key), let entry = entries[key] as? [String: Any], entry["enabled"] as? Bool == true,
                  let value = entry["value"] as? [String: Any], value["type"] as? String == "standard",
                  let parameters = value["parameters"] as? [Int], parameters.count == 3,
                  (0..<128).contains(parameters[1]), let flags = UInt32(exactly: parameters[2]) else { continue }
            let knownFlags: UInt32 = 0x001E0000
            guard flags & ~knownFlags == 0 else { continue }
            var modifiers: ShortcutModifiers = []
            if flags & 0x00020000 != 0 { modifiers.insert(.shift) }
            if flags & 0x00040000 != 0 { modifiers.insert(.control) }
            if flags & 0x00080000 != 0 { modifiers.insert(.option) }
            if flags & 0x00100000 != 0 { modifiers.insert(.command) }
            let binding = ShortcutBinding(keyCode: UInt16(parameters[1]), modifiers: modifiers)
            if binding.isRecordable, result[binding] == nil { result[binding] = id }
        }
        return result
    }
}

public struct ReleaseVersion: Comparable, Sendable {
    private let numbers: [Int]
    private let prerelease: [String]

    public init?(_ value: String) {
        let raw = value.hasPrefix("v") ? value.dropFirst() : value[...]
        let buildParts = raw.split(separator: "+", omittingEmptySubsequences: false)
        guard buildParts.count <= 2,
              buildParts.count == 1 || Self.identifiers(buildParts[1]) != nil else { return nil }
        let parts = buildParts[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        let components = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        let numbers = components.compactMap { Self.numeric($0) && ($0 == "0" || !$0.hasPrefix("0")) ? Int($0) : nil }
        guard components.count == 3, numbers.count == 3 else { return nil }
        self.numbers = numbers
        if parts.count == 2 {
            guard let identifiers = Self.identifiers(parts[1]),
                  identifiers.allSatisfy({ !Self.numeric($0) || $0 == "0" || !$0.hasPrefix("0") }) else { return nil }
            prerelease = identifiers.map(String.init)
        } else { prerelease = [] }
    }

    private static func numeric(_ value: some StringProtocol) -> Bool {
        !value.isEmpty && value.utf8.allSatisfy { (48...57).contains($0) }
    }

    private static func identifiers(_ value: Substring) -> [Substring]? {
        let parts = value.split(separator: ".", omittingEmptySubsequences: false)
        return parts.allSatisfy { part in
            !part.isEmpty && part.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
            }
        } ? parts : nil
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.numbers != rhs.numbers { return lhs.numbers.lexicographicallyPrecedes(rhs.numbers) }
        if lhs.prerelease.isEmpty != rhs.prerelease.isEmpty { return !lhs.prerelease.isEmpty }
        for (left, right) in zip(lhs.prerelease, rhs.prerelease) where left != right {
            let leftNumeric = numeric(left), rightNumeric = numeric(right)
            if leftNumeric != rightNumeric { return leftNumeric }
            if leftNumeric, left.count != right.count { return left.count < right.count }
            return left < right
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}
