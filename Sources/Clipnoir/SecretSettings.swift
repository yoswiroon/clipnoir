import ClipnoirCore
import Foundation

extension SecretSettings {
    init(defaults: UserDefaults) {
        self.init(
            detectSecretPatterns: defaults.object(forKey: "detectSecretPatterns") as? Bool ?? true,
            alwaysSecretApps: Set(defaults.stringArray(forKey: "alwaysSecretApps") ?? Self.defaultAlwaysSecretApps),
            secretExpirySeconds: defaults.object(forKey: "secretExpirySeconds") as? Int ?? Self.defaultExpirySeconds,
            requireAuthToPasteSecrets: defaults.object(forKey: "requireAuthToPasteSecrets") as? Bool ?? false,
            recordConcealed: defaults.object(forKey: "recordConcealed") as? Bool ?? true
        )
    }
}
