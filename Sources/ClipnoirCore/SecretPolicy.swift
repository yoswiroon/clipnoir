import Foundation

public struct SecretSettings: Sendable {
    public static let defaultAlwaysSecretApps = ["com.apple.Passwords", "com.apple.keychainaccess"]
    public static let defaultExpirySeconds = 86_400

    public var detectSecretPatterns: Bool
    public var alwaysSecretApps: Set<String>
    public var secretExpirySeconds: Int
    public var requireAuthToPasteSecrets: Bool
    public var recordConcealed: Bool

    public init(detectSecretPatterns: Bool = true, alwaysSecretApps: Set<String> = Set(Self.defaultAlwaysSecretApps),
                secretExpirySeconds: Int = Self.defaultExpirySeconds, requireAuthToPasteSecrets: Bool = false,
                recordConcealed: Bool = true) {
        self.detectSecretPatterns = detectSecretPatterns
        self.alwaysSecretApps = alwaysSecretApps
        self.secretExpirySeconds = secretExpirySeconds
        self.requireAuthToPasteSecrets = requireAuthToPasteSecrets
        self.recordConcealed = recordConcealed
    }

    public static func expiry(from date: Date, seconds: Int) -> Date? {
        seconds > 0 ? date.addingTimeInterval(TimeInterval(seconds)) : nil
    }
}

public enum SecretPolicy {
    public enum Decision: Equatable, Sendable { case secret(SecretSource), notSecret }

    public static func decide(kind: ClipKind, plainText: String?, isConcealed: Bool, sourceApp: SourceApp,
                              settings: SecretSettings = SecretSettings()) -> Decision {
        if let source = explicitSource(isConcealed: isConcealed, sourceApp: sourceApp, settings: settings) {
            return .secret(source)
        }
        if settings.detectSecretPatterns, let plainText, SecretPatterns.matches(plainText, kind: kind) {
            return .secret(.pattern)
        }
        return .notSecret
    }

    static func explicitSource(isConcealed: Bool, sourceApp: SourceApp, settings: SecretSettings) -> SecretSource? {
        if isConcealed { return .concealed }
        if let bundleID = sourceApp.bundleID, settings.alwaysSecretApps.contains(bundleID) { return .appRule }
        return nil
    }
}
