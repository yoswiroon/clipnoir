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
    var layoutRevision = 0

    @ObservationIgnored weak var window: NSWindow?
    @ObservationIgnored var onTabChanged: (() -> Void)?
    @ObservationIgnored var onBodyHeight: ((SettingsTab, CGFloat) -> Void)?
    private let model: HistoryModel
    private let alerts: HistoryAlertPresenter
    private let fixtureMode: Bool
    private let forceUntrusted: Bool
    private let showFailure: () -> Void
    private let captureStatus: () -> (shareMode: Bool, paused: Bool)
    private let timings: () -> DiagnosticsTimings

    init(preferences: SettingsPreferences, shortcuts: ShortcutSettings, updates: UpdateCheck, model: HistoryModel,
         alerts: HistoryAlertPresenter, fixtureMode: Bool, forceUntrusted: Bool,
         showFailure: @escaping () -> Void, captureStatus: @escaping () -> (Bool, Bool), timings: @escaping () -> DiagnosticsTimings) {
        self.preferences = preferences; self.shortcuts = shortcuts; self.updates = updates; self.model = model
        self.alerts = alerts; self.fixtureMode = fixtureMode; self.forceUntrusted = forceUntrusted
        self.showFailure = showFailure; self.captureStatus = captureStatus; self.timings = timings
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
            let service = SMAppService.mainApp
            if service.status != .requiresApproval {
                if enabled { try service.register() }
                else { try service.unregister() }
            }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            if SMAppService.mainApp.status == .requiresApproval {
                SMAppService.openSystemSettingsLoginItems()
            } else {
                notice = String(localized: "Couldn’t change launch at login.", comment: "Login item change failed")
            }
        }
    }

    func openAccessibility() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func selectApp() async -> String? {
        guard let window, window.attachedSheet == nil else { return nil }
        let picker = NSOpenPanel()
        picker.allowedContentTypes = [.applicationBundle]
        picker.canChooseFiles = true
        picker.canChooseDirectories = false
        picker.allowsMultipleSelection = false
        picker.directoryURL = FileManager.default.urls(for: .applicationDirectory, in: .localDomainMask).first
        SettingsDefaults.applyCaptureProtection(preferences.defaults, to: picker)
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
            notice = String(localized: "Couldn’t change the history limit.", comment: "History limit could not be applied")
        }
        await refreshStorage()
    }

    func confirmHistoryChange(delete: Bool) async {
        guard !editingHistory, !alerts.isPresenting, let window, window.attachedSheet == nil else { return }
        editingHistory = true
        defer { editingHistory = false }
        notice = nil
        showingSheet = true
        let title = delete ? String(localized: "Delete everything?", comment: "Confirm irreversible history reset") : HistoryAlertCopy.clearTitle
        let message = delete
            ? String(localized: "All items, including pins and the encryption key, will be removed. This cannot be undone.", comment: "Delete history and encryption key consequences")
            : HistoryAlertCopy.clearMessage
        let action = delete ? String(localized: "Delete everything", comment: "Confirm deleting all history") : HistoryAlertCopy.clearButton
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
            catch { notice = String(localized: "Couldn’t clear the history.", comment: "Clear history failed") }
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
            ? String(localized: "Diagnostics copied.", comment: "Copy diagnostics success")
            : String(localized: "Couldn’t copy diagnostics.", comment: "Copy diagnostics failed")
    }
}

@MainActor
final class SettingsWindowController: NSObject, NSWindowDelegate, NSToolbarDelegate {
    let window: NSWindow
    private let session: SettingsSession
    private var statusTask: Task<Void, Never>?
    private var monitors: [NSObjectProtocol] = []
    private let tabItems = SettingsTab.allCases.map { NSToolbarItem.Identifier($0.rawValue) }
    private var bodyHeights: [SettingsTab: CGFloat] = [:]
    private var positioned = false

    init(session: SettingsSession) {
        self.session = session
        window = SettingsPanel(session: session)
        super.init()
        window.delegate = self
        session.window = window
        session.onTabChanged = { [weak self] in self?.updateTab() }
        session.onBodyHeight = { [weak self] tab, height in self?.updateBodyHeight(height, for: tab) }
        let host = NSHostingView(rootView: SettingsBody(session: session))
        host.sizingOptions = []
        window.contentView = host
        let toolbar = NSToolbar(identifier: "Clipnoir.Settings")
        toolbar.autosavesConfiguration = false
        toolbar.allowsDisplayModeCustomization = false
        toolbar.delegate = self
        toolbar.displayMode = .iconAndLabel
        toolbar.centeredItemIdentifiers = Set(tabItems)
        window.toolbarStyle = .preference
        window.toolbar = toolbar
        toolbar.selectedItemIdentifier = NSToolbarItem.Identifier(session.tab.rawValue)
        window.title = session.tab.title
    }

    func present(tab: SettingsTab? = nil, activate: () -> Void = { NSApp.activate() }) {
        if let tab { session.tab = tab }
        session.refreshStatus()
        session.refreshBiometry()
        SettingsDefaults.applyCaptureProtection(session.preferences.defaults, to: window)
        updateHeight()
        if !positioned { window.center(); positioned = true }
        activate()
        if let sheet = window.attachedSheet {
            window.orderFrontRegardless()
            sheet.makeKeyAndOrderFront(nil)
        } else {
            window.level = .normal
            window.makeKeyAndOrderFront(nil)
            if !window.isKeyWindow || !window.isVisible {
                window.level = .floating
                window.orderFrontRegardless()
                window.makeKeyAndOrderFront(nil)
            }
        }
        if statusTask == nil {
            statusTask = Task { [weak self] in
                while !Task.isCancelled {
                    self?.session.refreshStatus()
                    do { try await Task.sleep(for: .seconds(1)) }
                    catch { return }
                }
            }
            let keyboardChanged = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
            monitors.append(DistributedNotificationCenter.default().addObserver(forName: keyboardChanged, object: nil, queue: .main) {
                [weak self] _ in MainActor.assumeIsolated { self?.session.layoutRevision &+= 1 }
            })
        }
        if session.tab == .history { Task { await session.refreshStorage() } }
    }

    func windowWillClose(_ notification: Notification) {
        session.shortcuts.cancelRecording()
        statusTask?.cancel()
        statusTask = nil
        monitors.forEach(DistributedNotificationCenter.default().removeObserver)
        monitors.removeAll()
    }

    func windowDidChangeScreen(_ notification: Notification) { updateHeight() }
    func windowDidResignKey(_ notification: Notification) {
        if window.attachedSheet == nil { window.level = .normal }
    }

    func window(_ window: NSWindow, willPositionSheet sheet: NSWindow, using rect: NSRect) -> NSRect {
        guard sheet is HistoryAlertPanel else { return rect }
        return NSRect(x: (window.frame.width - sheet.frame.width) / 2, y: window.frame.height - 104,
                      width: sheet.frame.width, height: 0)
    }

    private func updateTab() {
        window.toolbar?.selectedItemIdentifier = NSToolbarItem.Identifier(session.tab.rawValue)
        window.title = session.tab.title
        updateHeight()
        if session.tab == .history { Task { await session.refreshStorage() } }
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
        item.image = NSImage(systemSymbolName: tab.symbol, accessibilityDescription: tab.title)
        item.target = self
        item.action = #selector(selectTab(_:))
        return item
    }

    @objc private func selectTab(_ item: NSToolbarItem) {
        guard window.attachedSheet == nil, !session.showingSheet,
              let tab = SettingsTab(rawValue: item.itemIdentifier.rawValue) else {
            window.toolbar?.selectedItemIdentifier = NSToolbarItem.Identifier(session.tab.rawValue)
            return
        }
        session.tab = tab
    }
}

@MainActor
private final class SettingsPanel: NSPanel {
    private let session: SettingsSession
    init(session: SettingsSession) {
        self.session = session
        super.init(contentRect: NSRect(x: 0, y: 0, width: 592, height: 540),
                   styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        isFloatingPanel = false
        sharingType = .none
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
        if session.shortcuts.recording != nil, [.leftMouseDown, .rightMouseDown, .otherMouseDown].contains(event.type) {
            if let host = contentView {
                let point = host.convert(event.locationInWindow, from: nil)
                let coordinate = CGPoint(x: point.x, y: host.isFlipped ? point.y : host.bounds.height - point.y)
                if !session.shortcuts.recordingFrame.contains(coordinate) { session.shortcuts.cancelRecording() }
            }
        }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        session.shortcuts.record(event) || super.performKeyEquivalent(with: event)
    }
}
