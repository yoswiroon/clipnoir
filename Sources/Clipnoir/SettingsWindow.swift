import AppKit
import Carbon
import ClipnoirCore
import LocalAuthentication
import Observation
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

@MainActor @Observable
final class SettingsSession {
    let preferences: SettingsPreferences
    let shortcuts: ShortcutSettings
    let updates: UpdateCheck
    let showUpdate: (UpdateRelease) -> Void
    let version = AppVersion()
    var tab: SettingsTab = .general {
        didSet {
            guard tab != oldValue else { return }
            shortcuts.cancelRecording()
            notice = nil
            onTabChanged?()
        }
    }
    var bodyLimit: CGFloat = 660
    var showingSheet = false
    private(set) var trusted = false
    private(set) var hasTouchID = false
    private(set) var loginStatus: SMAppService.Status = .notRegistered
    private(set) var storage: HistoryStorageStats?
    private(set) var historyReady = false
    private(set) var canClear = false
    private(set) var editingHistory = false
    private(set) var notice: String?

    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored var onTabChanged: (() -> Void)?
    @ObservationIgnored var onBodyHeight: ((SettingsTab, CGFloat) -> Void)?
    let captureVisible: Bool
    private let model: HistoryModel
    private let alerts: HistoryAlertPresenter
    private let fixtureMode: Bool
    private let forceUntrusted: Bool
    private let showFailure: () -> Void
    private let captureStatus: () -> (shareMode: Bool, paused: Bool)
    private let timings: () -> DiagnosticsTimings

    init(preferences: SettingsPreferences, shortcuts: ShortcutSettings, updates: UpdateCheck, model: HistoryModel,
         alerts: HistoryAlertPresenter, fixtureMode: Bool, forceUntrusted: Bool, captureVisible: Bool = false,
         showFailure: @escaping () -> Void, captureStatus: @escaping () -> (Bool, Bool),
         timings: @escaping () -> DiagnosticsTimings, showUpdate: @escaping (UpdateRelease) -> Void = { _ in }) {
        self.preferences = preferences; self.shortcuts = shortcuts; self.updates = updates; self.model = model
        self.alerts = alerts; self.fixtureMode = fixtureMode; self.forceUntrusted = forceUntrusted
        self.captureVisible = captureVisible
        self.showFailure = showFailure; self.captureStatus = captureStatus; self.timings = timings
        self.showUpdate = showUpdate
    }

    func refreshStatus() {
        let nextTrusted = !forceUntrusted && PasteEngine.trusted
        if trusted != nextTrusted { trusted = nextTrusted }
        let nextLogin = fixtureMode
            ? (preferences.defaults.bool(forKey: "fixtureLaunchAtLogin") ? SMAppService.Status.enabled : .notRegistered)
            : SMAppService.mainApp.status
        if loginStatus != nextLogin { loginStatus = nextLogin }
        let ready = model.state == .ready
        if historyReady != ready { historyReady = ready }
        let clear = ready && model.index.hasUnpinnedItems
        if canClear != clear { canClear = clear }
    }

    func refreshBiometry() {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        hasTouchID = context.biometryType == .touchID
    }

    func setLogin(_ enabled: Bool) {
        notice = nil
        defer { refreshStatus() }
        if fixtureMode {
            preferences.defaults.set(enabled, forKey: "fixtureLaunchAtLogin")
            return
        }
        do {
            if try LoginItem.setEnabled(enabled) == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                notice = LoginItem.failureNote
            }
        }
    }

    func openAccessibility() {
        PasteEngine.openAccessibilitySettings()
    }

    func selectApp() async -> String? {
        guard let window, window.attachedSheet == nil else { return nil }
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.applicationBundle]
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        SettingsDefaults.applyCaptureProtection(preferences.defaults, to: picker, captureVisible: captureVisible)
        let response = await picker.beginSheetModal(for: window)
        guard response == .OK, let url = picker.url, let identifier = Bundle(url: url)?.bundleIdentifier else { return nil }
        preferences.alwaysSecretApps.insert(identifier)
        return identifier
    }

    func refreshStorage() async {
        refreshStatus()
        storage = await model.storageStats()
        refreshStatus()
    }

    func showInFinder() {
        if let directory = model.dataDirectory { NSWorkspace.shared.activateFileViewerSelecting([directory]) }
    }

    func changeLimit(_ limit: Int) async {
        guard !editingHistory, limit != preferences.maxUnpinnedItems else { return }
        editingHistory = true
        defer { editingHistory = false }
        notice = nil
        do {
            try await model.setItemLimit(limit)
            preferences.saveItemLimit(limit)
        } catch {
            notice = L10n.text("Couldn’t change the history limit.", comment: "History limit could not be applied")
        }
        await refreshStorage()
    }

    func confirmHistoryChange(delete: Bool) async {
        guard !editingHistory, !alerts.isPresenting, let window, window.attachedSheet == nil else { return }
        editingHistory = true
        defer { editingHistory = false }
        notice = nil
        showingSheet = true
        let title = delete ? L10n.text("Delete everything?", comment: "Confirm irreversible history reset") : HistoryAlertCopy.clearTitle
        let message = delete
            ? L10n.text("All items, including pins and the encryption key, will be removed. This cannot be undone.", comment: "Delete history and encryption key consequences")
            : HistoryAlertCopy.clearMessage
        let action = delete ? L10n.text("Delete Everything", comment: "Confirm deleting all history") : HistoryAlertCopy.clearButton
        let result = await alerts.show(title: title, message: message, actions: [
            .init(choice: .confirm, title: action, destructive: true),
            .init(choice: .cancel, title: HistoryAlertCopy.cancelButton)
        ], parent: window, caution: delete)
        showingSheet = false
        guard result == .confirm else { return }
        if delete {
            await model.resetAndReload()
            if model.failure != nil { showFailure() }
        } else {
            do { try await model.clearUnpinned() }
            catch { notice = L10n.text("Couldn’t clear the history.", comment: "Clear history failed") }
        }
        await refreshStorage()
    }

    func copyDiagnostics() async {
        let stats = await model.storageStats()
        refreshStatus()
        let capture = captureStatus()
        let configured = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.compactMap { action in
            (shortcuts.active[action] ?? shortcuts.saved(action)).map { (action, $0) }
        })
        let values = SettingsDiagnostics.Preferences(hideFromCapture: preferences.hideFromCapture,
            recordConcealed: preferences.recordConcealed, detectSecretPatterns: preferences.detectSecretPatterns,
            requireAuthToPasteSecrets: preferences.requireAuthToPasteSecrets, checkForUpdates: preferences.checkForUpdates,
            launchAtLogin: loginStatus == .enabled, accessibilityGranted: trusted, shareMode: capture.shareMode,
            capturePaused: capture.paused, alwaysSecretAppCount: preferences.alwaysSecretApps.count,
            secretExpirySeconds: preferences.secretExpirySeconds, maxUnpinnedItems: preferences.maxUnpinnedItems,
            centerPanel: preferences.panelPosition == .center, shortcuts: configured)
        let report = SettingsDiagnostics.build(appVersion: version.version, build: version.build, macOS: ProcessInfo.processInfo.operatingSystemVersion,
            preferences: values, storage: stats, timings: timings(), state: model.historyState)
        notice = PasteEngine.copy(report)
            ? L10n.text("Diagnostics copied.", comment: "Copy diagnostics success")
            : L10n.text("Couldn’t copy diagnostics.", comment: "Copy diagnostics failed")
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    let window: NSWindow
    private let session: SettingsSession
    private var statusTask: Task<Void, Never>?
    private let tabItems = SettingsTab.allCases.map { NSToolbarItem.Identifier($0.rawValue) }
    private var bodyHeights: [SettingsTab: CGFloat] = [:]
    private var positioned = false

    init(session: SettingsSession) {
        self.session = session
        window = SettingsPanel(session: session)
        super.init()
        window.delegate = self
        session.window = window
        session.shortcuts.announceRecording = { [weak window] in
            guard let window else { return }
            AccessibilityAnnouncement.post(ShortcutSettings.recordingPrompt, in: window)
        }
        session.shortcuts.announceWarning = { [weak window] message in
            if let window { AccessibilityAnnouncement.post(message, in: window) }
        }
        session.onTabChanged = { [weak self] in self?.updateTab() }
        session.onBodyHeight = { [weak self] tab, height in self?.updateBodyHeight(height, for: tab) }
        let host = NSHostingView(rootView: SettingsBody(session: session))
        host.sizingOptions = []
        window.contentView = host
        let toolbar = NSToolbar(identifier: "Clipnoir.Settings")
        toolbar.autosavesConfiguration = false
        toolbar.allowsDisplayModeCustomization = false
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        toolbar.centeredItemIdentifiers = Set(tabItems)
        window.toolbarStyle = .preference
        window.toolbar = toolbar
        updateToolbarSelection()
        window.title = session.tab.title
    }

    func present(tab: SettingsTab? = nil, activate: () -> Void = { NSApp.activate() }) {
        if let tab { session.tab = tab }
        session.refreshStatus()
        session.refreshBiometry()
        SettingsDefaults.applyCaptureProtection(session.preferences.defaults, to: window, captureVisible: session.captureVisible)
        updateHeight()
        if !positioned { window.center(); positioned = true }
        window.presentUtilityWindow(activate: activate)
        if statusTask == nil {
            statusTask = Task { [weak self] in
                while !Task.isCancelled {
                    self?.session.refreshStatus()
                    do { try await Task.sleep(for: .seconds(1)) }
                    catch { return }
                }
            }
        }
        if session.tab == .history { Task { await session.refreshStorage() } }
    }

    func windowWillClose(_ notification: Notification) {
        session.shortcuts.cancelRecording()
        statusTask?.cancel()
        statusTask = nil
    }

    func windowDidChangeScreen(_ notification: Notification) { updateHeight() }

    func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
        guard sheet is HistoryAlertPanel else { return rect }
        return NSRect(x: (window.frame.width - sheet.frame.width) / 2, y: window.frame.height - 104,
                      width: sheet.frame.width, height: 0)
    }

    private func updateTab() {
        updateToolbarSelection()
        window.title = session.tab.title
        updateHeight()
        if session.tab == .history { Task { await session.refreshStorage() } }
    }

    private func updateToolbarSelection() {
        guard let toolbar = window.toolbar else { return }
        let selection = NSToolbarItem.Identifier(session.tab.rawValue)
        toolbar.selectedItemIdentifier = selection
        for item in toolbar.items {
            guard let button = item.view as? NSButton else { continue }
            let selected = item.itemIdentifier == selection
            button.setAccessibilityValue(NSNumber(value: selected))
            button.contentTintColor = selected ? .controlAccentColor : nil
        }
    }

    private func updateBodyHeight(_ height: CGFloat, for tab: SettingsTab) {
        bodyHeights[tab] = ceil(height)
        if tab == session.tab { updateHeight() }
    }

    private func updateHeight() {
        let screen = window.screen ?? NSScreen.main
        let current = window.frame
        let chrome = current.height - window.contentLayoutRect.height
        let limit = max(160, (screen?.visibleFrame.height ?? 800) - chrome - 24)
        if session.bodyLimit != limit { session.bodyLimit = limit }
        let body = min(bodyHeights[session.tab] ?? 540, limit)
        let height = body + chrome
        guard abs(current.height - height) >= 1 else { return }
        let bottom = max(screen?.visibleFrame.minY ?? 0, current.maxY - height)
        window.setFrame(NSRect(x: current.minX, y: bottom, width: 592, height: height), display: window.isVisible)
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { tabItems }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { tabItems }
    func toolbarSelectableItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { tabItems }
    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        guard let tab = SettingsTab(rawValue: identifier.rawValue) else { return nil }
        let item = NSToolbarItem(itemIdentifier: identifier)
        item.label = tab.title
        item.paletteLabel = tab.title
        let button = SettingsTabButton()
        button.title = tab.title
        button.font = .systemFont(ofSize: 12)
        button.identifier = NSUserInterfaceItemIdentifier(identifier.rawValue)
        button.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: nil)
        button.symbolConfiguration = .init(pointSize: 20, weight: .regular)
        button.imagePosition = .imageAbove
        button.imageHugsTitle = true
        button.isBordered = false
        button.clipsToBounds = true
        let width = max(104, ceil(button.intrinsicContentSize.width) + 16)
        button.frame = NSRect(x: 0, y: 0, width: width, height: SettingsTabButton.height)
        button.widthAnchor.constraint(equalToConstant: width).isActive = true
        button.heightAnchor.constraint(equalToConstant: SettingsTabButton.height).isActive = true
        button.setAccessibilityRole(.radioButton)
        button.setAccessibilityLabel(tab.title)
        item.view = button
        item.target = self
        item.action = #selector(selectTab(_:))
        let menuItem = NSMenuItem(title: tab.title, action: item.action, keyEquivalent: "")
        menuItem.target = self
        menuItem.representedObject = tab.rawValue
        item.menuFormRepresentation = menuItem
        return item
    }

    @objc private func selectTab(_ sender: Any) {
        guard window.attachedSheet == nil, !session.showingSheet else {
            updateToolbarSelection()
            return
        }
        let identifier = (sender as? NSButton)?.identifier?.rawValue
            ?? (sender as? NSToolbarItem)?.itemIdentifier.rawValue
            ?? (sender as? NSMenuItem)?.representedObject as? String
        if let identifier, let tab = SettingsTab(rawValue: identifier) { session.tab = tab }
    }
}

extension NSWindow {
    @MainActor
    func presentUtilityWindow(level: NSWindow.Level = .normal, activate: () -> Void = { NSApp.activate() }) {
        activate()
        self.level = level
        if isMiniaturized { deminiaturize(nil) }
        // A key nonactivating panel can still sit behind the foreground app.
        orderFrontRegardless()
        (attachedSheet ?? self).makeKey()
    }
}

@MainActor
private final class SettingsTabButton: NSButton {
    static let height: CGFloat = 48

    override class var cellClass: AnyClass? {
        get { SettingsTabButtonCell.self }
        set {}
    }

    // Keep the button level with the native glass pill and cover the item's side insets.
    override var alignmentRectInsets: NSEdgeInsets { NSEdgeInsets(top: 0, left: 2, bottom: 0, right: 2) }
    override var mouseDownCanMoveWindow: Bool { false }
}

@MainActor
private final class SettingsTabButtonCell: NSButtonCell {
    private let contentOffset: CGFloat = 2

    // Widen the intrinsic image-to-title gap while keeping the native cell centered.
    override func drawImage(_ image: NSImage, withFrame frame: NSRect, in controlView: NSView) {
        super.drawImage(image, withFrame: frame.offsetBy(dx: 0, dy: controlView.isFlipped ? -contentOffset : contentOffset), in: controlView)
    }

    override func drawTitle(_ title: NSAttributedString, withFrame frame: NSRect, in controlView: NSView) -> NSRect {
        super.drawTitle(title, withFrame: frame.offsetBy(dx: 0, dy: controlView.isFlipped ? contentOffset : -contentOffset), in: controlView)
    }
}

@MainActor
private final class SettingsPanel: NSPanel, WindowShortcutHandling {
    private let session: SettingsSession
    init(session: SettingsSession) {
        self.session = session
        super.init(contentRect: NSRect(x: 0, y: 0, width: 592, height: 540),
                   styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isFloatingPanel = false
        SettingsDefaults.applyCaptureProtection(session.preferences.defaults, to: self, captureVisible: session.captureVisible)
        collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    }
    required init?(coder: NSCoder) { nil }
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { NSApp.isActive }
    override func resignKey() {
        session.shortcuts.cancelRecording()
        super.resignKey()
    }
    override func sendEvent(_ event: NSEvent) {
        if session.shortcuts.record(event) { return }
        if event.type == .keyDown, handleWindowShortcut(ShortcutBinding(event), isRepeat: event.isARepeat) { return }
        if session.shortcuts.recording != nil, [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type),
           let recorder = firstResponder as? ShortcutRecorderButton,
           !recorder.bounds.contains(recorder.convert(event.locationInWindow, from: nil)) {
            session.shortcuts.cancelRecording()
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if session.shortcuts.record(event) { return true }
        if event.type == .keyDown, handleWindowShortcut(ShortcutBinding(event), isRepeat: event.isARepeat) { return true }
        return super.performKeyEquivalent(with: event)
    }

    func handleWindowShortcut(_ binding: ShortcutBinding, isRepeat: Bool) -> Bool {
        guard binding.modifiers == .command, session.shortcuts.recording == nil,
              attachedSheet == nil, !session.showingSheet else { return false }
        switch Int(binding.keyCode) {
        case kVK_ANSI_1: session.tab = .general
        case kVK_ANSI_2: session.tab = .privacy
        case kVK_ANSI_3: session.tab = .history
        case kVK_ANSI_W:
            if !isRepeat { performClose(nil) }
        default: return false
        }
        return true
    }
}
