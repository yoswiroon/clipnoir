import Foundation

public enum DiagnosticsHistoryState: String, Sendable {
    case loading, ready, failed
}

public struct DiagnosticsTimings: Sendable {
    public var coldLaunchMS: Double?
    public var panelShownMS: Double?
    public var panelVisibleMS: Double?

    public init(coldLaunchMS: Double? = nil, panelShownMS: Double? = nil, panelVisibleMS: Double? = nil) {
        self.coldLaunchMS = coldLaunchMS
        self.panelShownMS = panelShownMS
        self.panelVisibleMS = panelVisibleMS
    }
}

public enum SettingsDiagnostics {
    public struct Preferences: Sendable {
        public let hideFromCapture: Bool
        public let recordConcealed: Bool
        public let detectSecretPatterns: Bool
        public let requireAuthToPasteSecrets: Bool
        public let checkForUpdates: Bool
        public let launchAtLogin: Bool
        public let accessibilityGranted: Bool
        public let shareMode: Bool
        public let capturePaused: Bool
        public let alwaysSecretAppCount: Int
        public let secretExpirySeconds: Int
        public let maxUnpinnedItems: Int
        public let centerPanel: Bool
        public let shortcuts: [ShortcutAction: ShortcutBinding]

        public init(hideFromCapture: Bool, recordConcealed: Bool, detectSecretPatterns: Bool, requireAuthToPasteSecrets: Bool,
                    checkForUpdates: Bool, launchAtLogin: Bool, accessibilityGranted: Bool, shareMode: Bool, capturePaused: Bool,
                    alwaysSecretAppCount: Int, secretExpirySeconds: Int, maxUnpinnedItems: Int, centerPanel: Bool,
                    shortcuts: [ShortcutAction: ShortcutBinding]) {
            self.hideFromCapture = hideFromCapture
            self.recordConcealed = recordConcealed
            self.detectSecretPatterns = detectSecretPatterns
            self.requireAuthToPasteSecrets = requireAuthToPasteSecrets
            self.checkForUpdates = checkForUpdates
            self.launchAtLogin = launchAtLogin
            self.accessibilityGranted = accessibilityGranted
            self.shareMode = shareMode
            self.capturePaused = capturePaused
            self.alwaysSecretAppCount = alwaysSecretAppCount
            self.secretExpirySeconds = secretExpirySeconds
            self.maxUnpinnedItems = maxUnpinnedItems
            self.centerPanel = centerPanel
            self.shortcuts = shortcuts
        }
    }

    public static func build(appVersion: String, build: String, macOS: OperatingSystemVersion, preferences: Preferences,
                             storage: HistoryStorageStats?, timings: DiagnosticsTimings, state: DiagnosticsHistoryState) -> String {
        func number(_ value: Int?) -> String { value.map(String.init) ?? "unavailable" }
        func milliseconds(_ value: Double?) -> String {
            guard let value, value.isFinite, value >= 0 else { return "unavailable" }
            return String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        func shortcut(_ action: ShortcutAction) -> String {
            guard let combo = preferences.shortcuts[action], combo.isRecordable else { return "unset" }
            return combo.modifiers.glyphs.joined() + combo.keyGlyph()
        }
        let safeVersion = ReleaseVersion(appVersion) != nil ? appVersion : "unavailable"
        let safeBuild = !build.isEmpty && build.utf8.allSatisfy { (48...57).contains($0) || $0 == 46 } ? build : "unavailable"
        return """
        app_version=\(safeVersion) (\(safeBuild))
        macos_version=\(macOS.majorVersion).\(macOS.minorVersion).\(macOS.patchVersion)
        hide_from_capture=\(preferences.hideFromCapture)
        record_concealed=\(preferences.recordConcealed)
        detect_secret_patterns=\(preferences.detectSecretPatterns)
        require_auth_to_paste_secrets=\(preferences.requireAuthToPasteSecrets)
        check_for_updates=\(preferences.checkForUpdates)
        launch_at_login=\(preferences.launchAtLogin)
        accessibility_granted=\(preferences.accessibilityGranted)
        share_mode=\(preferences.shareMode)
        capture_paused=\(preferences.capturePaused)
        always_secret_app_count=\(preferences.alwaysSecretAppCount)
        secret_expiry_seconds=\(preferences.secretExpirySeconds)
        max_unpinned_items=\(preferences.maxUnpinnedItems)
        panel_position=\(preferences.centerPanel ? "center" : "pointer")
        shortcut_open=\(shortcut(.openPanel))
        shortcut_share=\(shortcut(.shareMode))
        shortcut_pause=\(shortcut(.pauseCapture))
        shortcut_ignore=\(shortcut(.ignoreNext))
        items=\(number(storage?.items)) pinned=\(number(storage?.pinned)) secrets=\(number(storage?.secrets)) blobs=\(number(storage?.blobs)) bytes=\(number(storage?.bytes))
        cold_launch_ms=\(milliseconds(timings.coldLaunchMS))
        panel_shown_ms=\(milliseconds(timings.panelShownMS))
        panel_visible_ms=\(milliseconds(timings.panelVisibleMS))
        history_state=\(state.rawValue)
        """
    }
}
