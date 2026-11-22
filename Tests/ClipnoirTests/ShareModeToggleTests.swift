import AppKit
import Testing
@testable import Clipnoir

@Test @MainActor func shareModeToggleUpdatesMenuAndGlyph() throws {
    _ = NSApplication.shared
    var changes: [Bool] = []
    let status = StatusMenu(model: HistoryModel(), alerts: HistoryAlertPresenter(), watcher: nil,
                            shareMode: false, statusBar: nil, openPanel: {},
                            shareModeChanged: { changes.append($0) }, showFailure: {})
    let share = try #require(status.menu.item(at: 1))
    let normalGlyph = try #require(status.button.image)
    #expect(share.state == .off)
    #expect(normalGlyph.isTemplate)

    status.menu.performActionForItem(at: 1)
    let amberGlyph = try #require(status.button.image)
    #expect(share.state == .on)
    #expect(amberGlyph !== normalGlyph)
    #expect(!amberGlyph.isTemplate)
    #expect(status.button.accessibilityLabel() == "Clipnoir, share mode on")
    #expect(changes == [true])

    status.toggleShareMode(source: .hotkey)
    #expect(share.state == .off)
    #expect(status.button.image === normalGlyph)
    #expect(status.button.accessibilityLabel() == "Clipnoir")
    #expect(changes == [true, false])
}

@Test @MainActor func ignoreNextActionTogglesArmingAndCanDisarmWhilePaused() throws {
    let domain = "Clipnoir.IgnoreNextTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let watcher = PasteboardWatcher(model: HistoryModel(defaults: defaults), defaults: defaults)
    defer { watcher.stop() }

    watcher.toggleIgnoreNext()
    #expect(watcher.state.ignoreNext)
    watcher.toggleIgnoreNext()
    #expect(!watcher.state.ignoreNext)
    watcher.toggleIgnoreNext()
    watcher.setPaused(true)
    #expect(watcher.state.ignoreNext)
    watcher.toggleIgnoreNext()
    #expect(!watcher.state.ignoreNext)
    watcher.toggleIgnoreNext()
    #expect(!watcher.state.ignoreNext)
}

@Test(arguments: ["9.9.9", "v9.9.9"])
@MainActor func statusMenuPlacesTheFixtureReleaseBeforeSettings(tag: String) throws {
    _ = NSApplication.shared
    let options = try #require(PanelDevOptions.parse(["--show-settings", "--settings-tab", "general", "--fake-update", tag]))
    let updates = UpdateCheck(allowsNetwork: false, fakeVersion: options.fakeUpdate)
    updates.configure(enabled: true)
    guard case .available(let version, let url) = updates.state else {
        Issue.record("Expected a fixture release")
        return
    }
    #expect(version == "9.9.9")
    #expect(url.path.hasSuffix("/releases/tag/\(tag)"))
    let status = StatusMenu(model: HistoryModel(), alerts: HistoryAlertPresenter(), watcher: nil,
                            shareMode: false, statusBar: nil, openPanel: {},
                            shareModeChanged: { _ in }, showFailure: {}, updates: updates)
    status.menuNeedsUpdate(status.menu)
    let settings = try #require(status.menu.items.firstIndex { $0.keyEquivalent == "," })
    let update = status.menu.items[settings - 1]
    #expect(!update.isHidden)
    #expect(update.title == L10n.text("Update Available: \(version)…", comment: "Status menu link to the available release"))
}
