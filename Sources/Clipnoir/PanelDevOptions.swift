import Foundation

/// Only accepted with an explicit capture-disabled data directory.
struct PanelDevOptions: Equatable, Sendable {
    var keyFixture: SyntheticHistory.KeyFixture?
    var show = false
    var showSettings = false
    var settingsTab: SettingsTab?
    var query: String?
    var selection: Int?
    var appearance: String?
    var forceUntrusted = false
    var revealWithoutAuth = false
    var shareMode = false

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
            case "--share-mode": result.shareMode = true
            case "--force-untrusted": result.forceUntrusted = true
            case "--reveal-without-auth": result.revealWithoutAuth = true
            case "--panel-query", "--panel-select", "--appearance", "--key-fixture", "--settings-tab":
                guard index < arguments.count, !arguments[index].hasPrefix("--") else { return nil }
                let value = arguments[index]; index += 1
                switch flag {
                case "--key-fixture":
                    guard let fixture = SyntheticHistory.KeyFixture(rawValue: value) else { return nil }
                    result.keyFixture = fixture
                case "--panel-query": result.query = value
                case "--settings-tab":
                    guard let tab = SettingsTab(rawValue: value) else { return nil }
                    result.settingsTab = tab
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
        guard !(result.show && result.showSettings),
              result.show || (!result.shareMode && result.query == nil && result.selection == nil),
              result.showSettings || result.settingsTab == nil,
              result.show || result.showSettings || (result.appearance == nil && !result.forceUntrusted) else { return nil }
        return result
    }
}
