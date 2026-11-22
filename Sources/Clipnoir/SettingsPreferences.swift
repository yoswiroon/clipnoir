import AppKit
import ClipnoirCore
import Observation

enum SettingsTab: String, CaseIterable, Sendable {
    case general, privacy, history

    var title: String {
        switch self {
        case .general: L10n.text("General", comment: "General settings tab and window title")
        case .privacy: L10n.text("Privacy", comment: "Privacy settings tab and window title")
        case .history: L10n.text("History & Data", comment: "History settings tab and window title")
        }
    }
    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .privacy: "lock.shield"
        case .history: "internaldrive"
        }
    }
}

enum PanelPosition: String, CaseIterable {
    case pointer, center

    var title: String {
        switch self {
        case .pointer: L10n.text("At pointer", comment: "Place the clipboard panel at the pointer")
        case .center: L10n.text("Center of screen", comment: "Place the clipboard panel at screen center")
        }
    }
}

enum SettingsDefaults {
    static let itemLimits = [200, 500, 1_000, 2_000]
    static let expiryChoices = [3_600, 28_800, 86_400, 604_800, 0]

    static func maxItems(_ defaults: UserDefaults) -> Int {
        let count = defaults.integer(forKey: "maxUnpinnedItems")
        return itemLimits.contains(count) ? count : 500
    }
    static func position(_ defaults: UserDefaults) -> PanelPosition {
        defaults.string(forKey: "panelPosition").flatMap(PanelPosition.init(rawValue:)) ?? .pointer
    }
    static func hidesFromCapture(_ defaults: UserDefaults) -> Bool {
        defaults.object(forKey: "hideFromCapture") as? Bool ?? true
    }
    @MainActor static func applyCaptureProtection(_ defaults: UserDefaults, to window: NSWindow, captureVisible: Bool = false) {
        window.sharingType = captureVisible || !hidesFromCapture(defaults) ? .readOnly : .none
    }
}

@MainActor @Observable
final class SettingsPreferences {
    private static let checkForUpdatesKey = "checkForUpdates"
    let defaults: UserDefaults
    var hideFromCapture: Bool {
        didSet {
            defaults.set(hideFromCapture, forKey: "hideFromCapture")
            if oldValue != hideFromCapture { captureProtectionChanged?() }
        }
    }
    var detectSecretPatterns: Bool { didSet { defaults.set(detectSecretPatterns, forKey: "detectSecretPatterns") } }
    var recordConcealed: Bool { didSet { defaults.set(recordConcealed, forKey: "recordConcealed") } }
    var requireAuthToPasteSecrets: Bool { didSet { defaults.set(requireAuthToPasteSecrets, forKey: "requireAuthToPasteSecrets") } }
    var alwaysSecretApps: Set<String> { didSet { defaults.set(alwaysSecretApps.sorted(), forKey: "alwaysSecretApps") } }
    var secretExpirySeconds: Int {
        didSet {
            defaults.set(secretExpirySeconds, forKey: "secretExpirySeconds")
            if oldValue != secretExpirySeconds { expiryChanged?(oldValue) }
        }
    }
    var panelPosition: PanelPosition { didSet { defaults.set(panelPosition.rawValue, forKey: "panelPosition") } }
    private(set) var maxUnpinnedItems: Int
    var checkForUpdates: Bool {
        didSet {
            defaults.set(checkForUpdates, forKey: Self.checkForUpdatesKey)
            if oldValue != checkForUpdates { updateCheckChanged?() }
        }
    }
    var firstRunUpdateChoice: Bool { defaults.object(forKey: Self.checkForUpdatesKey) == nil || checkForUpdates }
    @ObservationIgnored var captureProtectionChanged: (() -> Void)?
    @ObservationIgnored var expiryChanged: ((Int) -> Void)?
    @ObservationIgnored var updateCheckChanged: (() -> Void)?

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let secrets = SecretSettings(defaults: defaults)
        hideFromCapture = SettingsDefaults.hidesFromCapture(defaults)
        detectSecretPatterns = secrets.detectSecretPatterns
        recordConcealed = secrets.recordConcealed
        requireAuthToPasteSecrets = secrets.requireAuthToPasteSecrets
        alwaysSecretApps = secrets.alwaysSecretApps
        secretExpirySeconds = secrets.secretExpirySeconds
        panelPosition = SettingsDefaults.position(defaults)
        maxUnpinnedItems = SettingsDefaults.maxItems(defaults)
        checkForUpdates = defaults.bool(forKey: Self.checkForUpdatesKey)
    }

    func saveItemLimit(_ limit: Int) {
        guard SettingsDefaults.itemLimits.contains(limit) else { return }
        maxUnpinnedItems = limit
        defaults.set(limit, forKey: "maxUnpinnedItems")
    }
}
