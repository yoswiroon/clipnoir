import AppKit
import Testing
@testable import Clipnoir

@Test @MainActor func shareModeAndPauseUpdateMenuAndGlyphInEitherOrder() async throws {
    _ = NSApplication.shared
    let domain = "Clipnoir.StatusMenuTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = HistoryModel(defaults: defaults)
    await model.load(directory: directory)
    try #require(model.state == .ready)
    let watcher = PasteboardWatcher(model: model, defaults: defaults)
    defer { watcher.stop() }
    var changes: [Bool] = []
    let status = StatusMenu(model: model, alerts: HistoryAlertPresenter(), watcher: watcher,
                            shareMode: false, statusBar: nil, openPanel: {},
                            shareModeChanged: { changes.append($0) }, showFailure: {})
    let share = try #require(status.menu.item(at: 1))
    let pauseIndex = status.menu.indexOfItem(withTarget: status, andAction: #selector(StatusMenu.togglePause))
    try #require(pauseIndex >= 0)
    let pause = try #require(status.menu.item(at: pauseIndex))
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

    status.menu.performActionForItem(at: pauseIndex)
    let combinedGlyph = try #require(status.button.image)
    #expect(share.state == .on)
    #expect(pause.state == .on)
    #expect(combinedGlyph !== amberGlyph)
    #expect(!combinedGlyph.isTemplate)
    #expect(status.button.accessibilityLabel() == "Clipnoir, share mode on, capture paused")

    status.toggleShareMode(source: .hotkey)
    let pausedGlyph = try #require(status.button.image)
    #expect(share.state == .off)
    #expect(pause.state == .on)
    #expect(pausedGlyph !== normalGlyph)
    #expect(pausedGlyph.isTemplate)
    #expect(status.button.accessibilityLabel() == "Clipnoir, capture paused")
    #expect(changes == [true, false])

    status.togglePause()
    #expect(pause.state == .off)
    #expect(status.button.image === normalGlyph)
    #expect(status.button.accessibilityLabel() == "Clipnoir")

    status.togglePause()
    #expect(status.button.image === pausedGlyph)
    status.toggleShareMode(source: .hotkey)
    #expect(status.button.image === combinedGlyph)
    status.menu.performActionForItem(at: pauseIndex)
    #expect(pause.state == .off)
    #expect(status.button.image === amberGlyph)
    status.menu.performActionForItem(at: 1)
    #expect(status.button.image === normalGlyph)
    #expect(changes == [true, false, true, false])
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
    guard case .available(let release) = updates.state else {
        Issue.record("Expected a fixture release")
        return
    }
    #expect(release.version == "9.9.9")
    #expect(release.page.path.hasSuffix("/releases/tag/\(tag)"))
    var offeredVersion: String?
    let status = StatusMenu(model: HistoryModel(), alerts: HistoryAlertPresenter(), watcher: nil,
                            shareMode: false, statusBar: nil, openPanel: {},
                            shareModeChanged: { _ in }, showFailure: {}, updates: updates,
                            showUpdate: { offeredVersion = $0.version })
    status.menuNeedsUpdate(status.menu)
    let settings = try #require(status.menu.items.firstIndex { $0.keyEquivalent == "," })
    let update = status.menu.items[settings - 1]
    #expect(!update.isHidden)
    #expect(update.title == L10n.text("Update Available: \(release.version)…", comment: "Status menu command to open the update alert"))
    status.menu.performActionForItem(at: settings - 1)
    #expect(offeredVersion == release.version)
}
