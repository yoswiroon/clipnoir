import AppKit
import Carbon
import Foundation
import Testing
import ClipnoirCore
@testable import Clipnoir

@Test @MainActor func settingsPreferencesMapToTheirIsolatedDefaults() throws {
    let domain = "Clipnoir.SettingsTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let settings = SettingsPreferences(defaults: defaults)
    #expect(settings.hideFromCapture)
    #expect(settings.recordConcealed)
    #expect(settings.detectSecretPatterns)
    #expect(!settings.requireAuthToPasteSecrets)
    #expect(!settings.checkForUpdates)
    #expect(settings.firstRunUpdateChoice)
    #expect(settings.panelPosition == .pointer)
    #expect(settings.maxUnpinnedItems == 500)
    #expect(settings.secretExpirySeconds == 86_400)
    settings.hideFromCapture = false
    settings.recordConcealed = false
    settings.detectSecretPatterns = false
    settings.requireAuthToPasteSecrets = true
    settings.checkForUpdates = true
    settings.panelPosition = .center
    settings.alwaysSecretApps = []
    settings.secretExpirySeconds = 0
    settings.saveItemLimit(200)
    let capture = SecretSettings(defaults: defaults)
    #expect(!SettingsDefaults.hidesFromCapture(defaults))
    #expect(!capture.recordConcealed)
    #expect(!capture.detectSecretPatterns)
    #expect(capture.requireAuthToPasteSecrets)
    #expect(capture.alwaysSecretApps.isEmpty)
    #expect(capture.secretExpirySeconds == 0)
    #expect(defaults.bool(forKey: "checkForUpdates"))
    #expect(SettingsDefaults.position(defaults) == .center)
    #expect(defaults.string(forKey: "panelPosition") == "center")
    #expect(SettingsDefaults.maxItems(defaults) == 200)
    let binding = ShortcutBinding(keyCode: 8, modifiers: .option)
    defaults.set(try JSONEncoder().encode([ShortcutAction.openPanel: ShortcutOverride.cleared,
                                          .pauseCapture: .custom(binding)]), forKey: "globalShortcuts")
    let shortcuts = ShortcutSettings(defaults: defaults)
    #expect(shortcuts.saved(.openPanel) == nil)
    #expect(shortcuts.saved(.pauseCapture) == binding)
    #expect(shortcuts.saved(.shareMode) == ShortcutAction.shareMode.defaultBinding)
}

@Test @MainActor func existingUpdateChoicesStayExplicit() throws {
    let domain = "Clipnoir.UpdateChoiceTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let preferences = SettingsPreferences(defaults: defaults)
    #expect(preferences.firstRunUpdateChoice)
    #expect(defaults.object(forKey: "checkForUpdates") == nil)
    preferences.checkForUpdates = false
    #expect(!SettingsPreferences(defaults: defaults).firstRunUpdateChoice)
    preferences.checkForUpdates = true
    #expect(SettingsPreferences(defaults: defaults).checkForUpdates)
}

@Test func settingsFixtureFlagsAreStrict() {
    let options = PanelDevOptions.parse(["--show-settings", "--settings-tab", "privacy", "--appearance", "dark"])
    #expect(options?.showSettings == true)
    #expect(options?.settingsTab == .privacy)
    #expect(options?.appearance == "dark")
    #expect(PanelDevOptions.parse(["--show-settings", "--force-untrusted"])?.forceUntrusted == true)
    for flags in [["--settings-tab", "general"], ["--show-settings", "--settings-tab", "other"],
                  ["--show-panel", "--show-settings"], ["--show-settings", "--share-mode"]] {
        #expect(PanelDevOptions.parse(flags) == nil)
    }
}

@Test @MainActor func panelBenchmarkReferenceIsOptInAndHistoryFree() {
    #expect(DevCommands.PanelBenchmark(["2"][...])?.referenceBare == false)
    #expect(DevCommands.PanelBenchmark(["2", "--reference-bare", "--idle-seconds", "90"][...])?.referenceBare == true)
    #expect(DevCommands.PanelBenchmark(["2", "--reference-bare", "--data-dir", "build/fixture"][...]) == nil)
    #expect(DevCommands.PanelBenchmark(["2", "--reference-bare", "--reference-bare"][...]) == nil)
}

@Test @MainActor func recorderNoticesResetWithoutHidingUnavailableSavedBindings() throws {
    let domain = "Clipnoir.ShortcutTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let share = try #require(ShortcutAction.shareMode.defaultBinding)
    let pause = ShortcutBinding(keyCode: UInt16(kVK_ANSI_P), modifiers: [.control, .option, .command])
    defaults.set(try JSONEncoder().encode([ShortcutAction.pauseCapture: ShortcutOverride.custom(pause)]),
                 forKey: "globalShortcuts")
    let shortcuts = ShortcutSettings(defaults: defaults, makeHotKeys: { ShortcutTestRegistrar(taken: share) },
                                     systemShortcuts: { [:] })
    shortcuts.install()
    defer { shortcuts.stop() }
    let launchWarning = try #require(shortcuts.warning(for: .shareMode))
    let unavailable = try #require(shortcuts.unavailableLabel(for: .shareMode))
    #expect(shortcuts.saved(.shareMode) == share)
    #expect(shortcuts.active[.shareMode] == nil)
    #expect(unavailable == "\(share.display), used by another app")
    #expect(shortcuts.unavailableLabel(for: .pauseCapture) == nil)

    func record(_ action: ShortcutAction, binding: ShortcutBinding) {
        shortcuts.beginRecording(action)
        #expect(shortcuts.record(keyCode: binding.keyCode, modifiers: binding.modifiers))
    }
    record(.ignoreNext, binding: pause)
    #expect(shortcuts.warning(for: .ignoreNext)?.contains(ShortcutAction.pauseCapture.title) == true)
    shortcuts.beginRecording(.openPanel)
    #expect(shortcuts.warning(for: .ignoreNext) == nil)
    #expect(shortcuts.warning(for: .shareMode) == launchWarning)

    record(.shareMode, binding: pause)
    #expect(shortcuts.warning(for: .shareMode)?.contains(ShortcutAction.pauseCapture.title) == true)
    #expect(shortcuts.unavailableLabel(for: .shareMode) == unavailable)
    let clear = ShortcutBinding(keyCode: UInt16(kVK_Delete), modifiers: [])
    record(.pauseCapture, binding: clear)
    #expect(shortcuts.saved(.pauseCapture) == nil)
    #expect(shortcuts.active[.pauseCapture] == nil)
    #expect(shortcuts.warning(for: .shareMode) == launchWarning)
    #expect(shortcuts.unavailableLabel(for: .shareMode) == unavailable)

    record(.shareMode, binding: pause)
    #expect(shortcuts.active[.shareMode] == pause)
    #expect(shortcuts.warning(for: .shareMode) == nil)
    #expect(shortcuts.unavailableLabel(for: .shareMode) == nil)
    record(.shareMode, binding: clear)
    #expect(shortcuts.saved(.shareMode) == nil)
    #expect(shortcuts.unavailableLabel(for: .shareMode) == nil)
}

@MainActor
private struct ShortcutTestRegistrar: ShortcutRegistrar {
    let taken: ShortcutBinding

    func register(_ binding: ShortcutBinding, for shortcut: ShortcutAction,
                  action: @escaping (CFTimeInterval) -> Void) throws(GlobalHotKey.RegistrationError) {
        if binding == taken { throw .status(OSStatus(eventHotKeyExistsErr)) }
    }
    func unregister(_ shortcut: ShortcutAction) {}
    func invalidate() {}
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["CLIPNOIR_WINDOW_TEST"] == "1"))
@MainActor func settingsBecomesKeyWhenActivationIsSkipped() async throws {
    let application = NSApplication.shared
    let previousPolicy = application.activationPolicy()
    application.setActivationPolicy(.accessory)
    defer { application.setActivationPolicy(previousPolicy) }
    let domain = "Clipnoir.WindowTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: domain))
    defer { defaults.removePersistentDomain(forName: domain) }
    let model = HistoryModel(defaults: defaults)
    let session = SettingsSession(preferences: SettingsPreferences(defaults: defaults),
        shortcuts: ShortcutSettings(defaults: defaults), updates: UpdateCheck(), model: model,
        alerts: HistoryAlertPresenter(defaults: defaults), fixtureMode: true, forceUntrusted: true,
        showFailure: {}, captureStatus: { (false, false) }, timings: { .init() })
    let controller = SettingsWindowController(session: session)
    defer { controller.window.close() }
    controller.present(tab: .privacy, activate: {})
    for _ in 0..<10 where !controller.window.isKeyWindow || !controller.window.isVisible {
        try await Task.sleep(for: .milliseconds(20))
    }
    #expect(controller.window.isVisible)
    #expect(controller.window.isKeyWindow)
    #expect(controller.window.title == SettingsTab.privacy.title)
    #expect(controller.window.frame.width == 592)
    #expect(controller.window.sharingType == .none)
    let toolbar = try #require(controller.window.toolbar)
    #expect(toolbar.items.map(\.label) == SettingsTab.allCases.map(\.title))
    #expect(toolbar.items.allSatisfy {
        guard let button = $0.view as? NSButton else { return false }
        return button.image != nil && button.title == $0.label && button.imagePosition == .imageAbove
    })
    #expect(toolbar.selectedItemIdentifier?.rawValue == SettingsTab.privacy.rawValue)
    let general = try #require(toolbar.items.first)
    #expect(application.sendAction(try #require(general.action), to: general.target, from: general))
    #expect(session.tab == .general)
    #expect(toolbar.selectedItemIdentifier?.rawValue == SettingsTab.general.rawValue)
}

@Test @MainActor func resettingAReadyFixtureRotatesItsKeyAndRejectsOldCaptureWork() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = HistoryModel()
    await model.load(directory: directory)
    let now = Date()
    let fixture = NewItem(kind: .text, representations: [.init(type: CapturePolicy.plainType, data: Data([65]))],
                        preview: "A", searchText: "A", charCount: 1, createdAt: now)
    let oldGeneration = model.captureGeneration
    await model.add(fixture, generation: oldGeneration)
    #expect(await model.storageStats()?.items == 1)
    await model.resetAndReload()
    #expect(model.state == .ready)
    #expect(model.captureGeneration != oldGeneration)
    await model.add(fixture, generation: oldGeneration)
    #expect(await model.storageStats()?.items == 0)
    #expect((try? HistoryStore.openReadOnly(directory: directory, keys: SyntheticHistory.keys)) == nil)
    let reopened = try HistoryStore.openReadOnly(directory: directory, keys: SyntheticHistory.provider(fixture: nil, directory: directory))
    #expect(try await reopened.stats().itemCount == 0)
    try await reopened.close()
    await model.add(fixture, generation: model.captureGeneration)
    #expect(await model.storageStats()?.items == 1)
}

@Test @MainActor func utilityWindowAlwaysRaisesAtNormalLevel() {
    _ = NSApplication.shared
    let window = WindowOrderingSpy()
    window.level = .floating
    for _ in 0..<2 {
        window.steps.removeAll()
        window.presentUtilityWindow(activate: {})
        #expect(window.steps == [.raise(.normal), .makeKey])
        #expect(window.level == .normal)
    }
}

@Test @MainActor func utilityWindowRestoresTheParentAndKeepsTheSheetKey() {
    _ = NSApplication.shared
    let parent = WindowOrderingSpy()
    let sheet = WindowOrderingSpy()
    parent.minimized = true
    parent.attached = sheet
    parent.presentUtilityWindow(activate: {})
    #expect(parent.steps == [.restore, .raise(.normal)])
    #expect(parent.level == .normal)
    #expect(sheet.steps == [.makeKey])
}

@MainActor
private final class WindowOrderingSpy: NSWindow {
    enum Step: Equatable {
        case restore
        case raise(NSWindow.Level)
        case makeKey
    }
    var steps: [Step] = []
    var minimized = false
    var attached: NSWindow?

    override var isKeyWindow: Bool { true }
    override var isVisible: Bool { true }
    override var isMiniaturized: Bool { minimized }
    override var attachedSheet: NSWindow? { attached }

    override func deminiaturize(_ sender: Any?) { steps.append(.restore); minimized = false }
    override func orderFrontRegardless() { steps.append(.raise(level)) }
    override func makeKey() { steps.append(.makeKey) }
}
