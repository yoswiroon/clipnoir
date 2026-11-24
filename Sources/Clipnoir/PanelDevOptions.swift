import Foundation
import ClipnoirCore

enum FirstRunFixture: String, CaseIterable, Sendable {
    case welcome = "step1"
    case waiting = "step2-waiting"
    case granted = "step2-granted"
    case troubleshooting = "step2-trouble"
    case ready = "step3"
    case skipped = "step3-skipped"
    case noticed = "step3-noticed"

    var step: FirstRunFlow.Step {
        switch self {
        case .welcome: .welcome
        case .waiting: .accessibility(.waiting)
        case .granted: .accessibility(.granted)
        case .troubleshooting: .accessibility(.troubleshooting)
        case .ready: .ready(copyOnly: false, noticed: false)
        case .skipped: .ready(copyOnly: true, noticed: false)
        case .noticed: .ready(copyOnly: false, noticed: true)
        }
    }

    var simulatedTrust: Bool? {
        switch self {
        case .welcome: nil
        case .waiting, .troubleshooting, .skipped: false
        case .granted, .ready, .noticed: true
        }
    }
}

/// Only accepted with an explicit capture-disabled data directory.
struct PanelDevOptions: Equatable, Sendable {
    var keyFixture: SyntheticHistory.KeyFixture?
    var show = false
    var showSettings = false
    var settingsTab: SettingsTab?
    var showFirstRun = false
    var firstRunState: FirstRunFixture?
    var query: String?
    var selection: Int?
    var appearance: String?
    var language: L10n.Language?
    var forceUntrusted = false
    var revealWithoutAuth = false
    var shareMode = false
    var captureVisible = false
    var simulateReduceTransparency = false
    var simulateIncreaseContrast = false
    var simulateReduceMotion = false
    var fakeUpdate: String?
    var fakeUpdateDMG: URL?

    static func parse(_ arguments: [String]) -> Self? {
        var result = Self()
        var seen = Set<String>()
        var index = 0
        while index < arguments.count {
            let flag = arguments[index]
            guard seen.insert(flag).inserted else { return nil }
            index += 1
            switch flag {
            case "--show-panel": result.show = true
            case "--show-settings": result.showSettings = true
            case "--show-first-run": result.showFirstRun = true
            case "--share-mode": result.shareMode = true
            case "--force-untrusted": result.forceUntrusted = true
            case "--reveal-without-auth": result.revealWithoutAuth = true
            case "--capture-visible": result.captureVisible = true
            case "--simulate-reduce-transparency": result.simulateReduceTransparency = true
            case "--simulate-increase-contrast": result.simulateIncreaseContrast = true
            case "--simulate-reduce-motion": result.simulateReduceMotion = true
            case "--fake-update", "--fake-update-dmg", "--panel-query", "--panel-select", "--appearance", "--language", "--key-fixture", "--settings-tab", "--first-run-state":
                guard index < arguments.count, !arguments[index].hasPrefix("--") else { return nil }
                let value = arguments[index]; index += 1
                switch flag {
                case "--fake-update":
                    guard ReleaseVersion(value) != nil else { return nil }
                    result.fakeUpdate = value
                case "--fake-update-dmg":
                    guard !value.isEmpty else { return nil }
                    result.fakeUpdateDMG = URL(fileURLWithPath: value).standardizedFileURL
                case "--key-fixture":
                    guard let fixture = SyntheticHistory.KeyFixture(rawValue: value) else { return nil }
                    result.keyFixture = fixture
                case "--panel-query": result.query = value
                case "--settings-tab":
                    guard let tab = SettingsTab(rawValue: value) else { return nil }
                    result.settingsTab = tab
                case "--first-run-state":
                    guard let state = FirstRunFixture(rawValue: value) else { return nil }
                    result.firstRunState = state
                case "--language":
                    guard let language = L10n.Language(rawValue: value) else { return nil }
                    result.language = language
                case "--panel-select":
                    guard !value.isEmpty, value.utf8.allSatisfy({ (48...57).contains($0) }), let n = Int(value) else { return nil }
                    result.selection = n
                default:
                    guard value == "light" || value == "dark" else { return nil }
                    result.appearance = value
                }
            default: return nil
            }
        }
        // State overrides belong to the explicit one-shot screenshot launch.
        guard [result.show, result.showSettings, result.showFirstRun].filter({ $0 }).count <= 1,
              result.fakeUpdateDMG == nil || result.fakeUpdate != nil,
              result.show || (!result.shareMode && result.query == nil && result.selection == nil),
              result.showSettings || result.settingsTab == nil,
              result.showFirstRun || result.firstRunState == nil,
              result.show || result.showSettings || result.showFirstRun ||
                (result.appearance == nil && result.language == nil && !result.forceUntrusted) else { return nil }
        return result
    }
}
