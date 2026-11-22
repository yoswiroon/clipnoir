import AppKit
import Carbon
import ClipnoirCore
import OSLog
import QuartzCore

@main
@MainActor
struct ClipnoirApp {
    static func main() async {
        let command = DevCommands.parse(Array(CommandLine.arguments.dropFirst()))
        if case .dataDirectory(_, let options) = command, let language = options.language {
            L10n.useFixtureLanguage(language)
        }
        await DevCommands.runHeadless(command)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate(command: command)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let command: DevCommands.Command
    private let defaults: UserDefaults
    private let fixtureDomain: String?
    private let historyModel: HistoryModel
    private let historyAlerts: HistoryAlertPresenter
    private let shortcuts: ShortcutSettings
    private lazy var preferences = SettingsPreferences(defaults: defaults)
    private lazy var updates = UpdateCheck()
    private var settingsController: SettingsWindowController?
    private var firstRunController: FirstRunWindowController?
    private static let firstRunKey = "firstRunCompleted"
    init(command: DevCommands.Command) {
        self.command = command
        if case .dataDirectory(_, let options) = command {
            let suite = "io.github.yoswiroon.clipnoir.fixture.\(UUID().uuidString)"
            guard let isolatedDefaults = UserDefaults(suiteName: suite) else { preconditionFailure("Could not isolate fixture preferences") }
            defaults = isolatedDefaults
            fixtureDomain = suite
            if options.showFirstRun { isolatedDefaults.set(false, forKey: "hideFromCapture") }
        } else {
            defaults = .standard
            fixtureDomain = nil
        }
        historyModel = HistoryModel(defaults: defaults)
        historyAlerts = HistoryAlertPresenter(defaults: defaults)
        shortcuts = ShortcutSettings(defaults: defaults)
    }
    private var pasteboardWatcher: PasteboardWatcher?
    private var statusMenu: StatusMenu?
    private var failureAlert: HistoryFailureAlert?
    private var panel: ClipboardPanel?
    private static let shareModeKey = "shareMode"
    private struct PanelSample {
        let shownMS: Double
        let visibleMS: Double?
    }
    private var samples: [PanelSample] = []
    private var coldLaunchMS = 0.0
    private var lastPanelSample: PanelSample?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Clipnoir", category: "perf")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if case .capture(let mode) = command {
            CaptureFixture.run(mode: mode)
            return
        }
        // An empty database from a previous launch is still an existing install.
        let existingStore = if case .normal = command { HistoryStore.exists(in: HistoryStore.defaultDirectory()) } else { false }
        switch command {
        case .benchmark: historyModel.installBenchmark()
        case .dataDirectory: break
        default: pasteboardWatcher = PasteboardWatcher(model: historyModel, defaults: defaults)
        }
        let shareMode = switch command {
        case .dataDirectory(_, let options): options.shareMode
        case .benchmark: false
        default: defaults.bool(forKey: Self.shareModeKey)
        }
        failureAlert = HistoryFailureAlert(model: historyModel, alerts: historyAlerts)
        let menu = StatusMenu(model: historyModel, alerts: historyAlerts, watcher: pasteboardWatcher, shareMode: shareMode,
            openPanel: { [weak self] in self?.openPanel() },
            shareModeChanged: { [weak self] enabled in self?.applyShareMode(enabled) },
            showFailure: { [weak self] in self?.failureAlert?.show() },
            openSettings: { [weak self] in self?.openSettings() })
        statusMenu = menu
        registerShortcuts()
        observeKeyRecovery()
        coldLaunchMS = Self.processAgeMS()
        logger.info("Cold launch ms: \(self.coldLaunchMS, privacy: .public)")
        if case .normal = command, defaults.bool(forKey: "checkForUpdates") { updates.configure(enabled: true) }
        var benchmarkCount: Int?
        if case .benchmark(let count) = command { benchmarkCount = count }
        // Keep status-item readiness independent of panel construction. This block
        // runs on the next main-loop turn, without ever ordering the panel onscreen.
        let count = benchmarkCount
        DispatchQueue.main.async { [self] in
            var forceUntrusted = false
            var revealWithoutAuth = false
            if case .dataDirectory(_, let options) = command {
                forceUntrusted = options.forceUntrusted
                revealWithoutAuth = options.revealWithoutAuth
                if let appearance = options.appearance {
                    NSApp.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                }
            }
            let prepared = ClipboardPanel(model: historyModel, forceUntrusted: forceUntrusted, revealWithoutAuth: revealWithoutAuth,
                                          shareMode: menu.shareMode, openShortcut: shortcuts.active[.openPanel],
                                          shareShortcut: shortcuts.active[.shareMode], defaults: defaults,
                                          showSettings: { [weak self] in self?.openSettings() }) {
                [weak self] in self?.pasteboardWatcher?.checkNow()
            }
            prepared.prepareOffscreen()
            panel = prepared
            if let count { Task { await benchmark(count: count) } }
            else {
                Task {
                    if case .dataDirectory(let directory, let options) = command {
                        await historyModel.load(directory: directory, keyFixture: options.keyFixture)
                        if options.show {
                            _ = await showPanel(start: CACurrentMediaTime())
                            prepared.applyDevOptions(query: options.query, selection: options.selection)
                        }
                        if options.showSettings { openSettings(tab: options.settingsTab ?? .general) }
                        if options.showFirstRun {
                            openFirstRun(fixture: options.firstRunState, forceUntrusted: options.forceUntrusted)
                        }
                    } else {
                        await historyModel.load()
                        switch FirstRunDecision.decide(hasCompletionKey: defaults.object(forKey: Self.firstRunKey) != nil,
                                                       storeExisted: existingStore, createdEmptyStore: historyModel.createdEmptyStore) {
                        case .show: openFirstRun()
                        case .markCompleted: defaults.set(true, forKey: Self.firstRunKey)
                        case .none: break
                        }
                    }
                    if historyModel.failure != nil { failureAlert?.show() }
                }
            }
        }
    }

    private func registerShortcuts() {
        shortcuts.perform = { [weak self] action, start in
            guard let self else { return }
            switch action {
            case .openPanel: Task { _ = await showPanel(start: start, fromHotkey: true) }
            case .shareMode: statusMenu?.toggleShareMode(source: .hotkey)
            case .pauseCapture: statusMenu?.togglePause()
            case .ignoreNext: statusMenu?.ignoreNext()
            }
        }
        shortcuts.changed = { [weak self] in self?.updateShortcutLabels() }
        shortcuts.install()
        updateShortcutLabels()
    }

    private func updateShortcutLabels() {
        statusMenu?.setShortcuts(shortcuts.active)
        panel?.setShortcuts(shortcuts.active)
    }

    private func openFirstRun(fixture: FirstRunFixture? = nil, forceUntrusted: Bool = false) {
        let controller = FirstRunWindowController(defaults: defaults, shortcuts: shortcuts, fixtureMode: fixtureDomain != nil,
            fixture: fixture, forceUntrusted: forceUntrusted, onClose: { [weak self] in
                self?.defaults.set(true, forKey: Self.firstRunKey)
                self?.firstRunController = nil
            }, showLoginNote: { [weak self] note in
                guard let self else { return }
                Task {
                    _ = await historyAlerts.show(title: L10n.text("Open Clipnoir at login", comment: "First-run login item notice title"),
                        message: note, actions: [
                            .init(choice: .confirm, title: L10n.text("OK", comment: "Dismiss the first-run login item notice"))
                        ], defaultChoice: .confirm)
                }
            })
        firstRunController = controller
        controller.present()
    }

    private func openSettings(tab: SettingsTab? = nil) {
        panel?.orderOut(nil)
        if settingsController == nil {
            preferences.captureProtectionChanged = { [weak self] in self?.updateCaptureProtection() }
            preferences.expiryChanged = { [weak self] _ in Task { await self?.historyModel.reconfigureExpiry() } }
            preferences.updateCheckChanged = { [weak self] in
                guard let self else { return }
                updates.configure(enabled: preferences.checkForUpdates)
            }
            let forceUntrusted: Bool
            if case .dataDirectory(_, let options) = command { forceUntrusted = options.forceUntrusted }
            else { forceUntrusted = false }
            let session = SettingsSession(preferences: preferences, shortcuts: shortcuts, updates: updates, model: historyModel,
                alerts: historyAlerts, fixtureMode: fixtureDomain != nil, forceUntrusted: forceUntrusted,
                showFailure: { [weak self] in self?.failureAlert?.show() },
                captureStatus: { [weak self] in
                    (self?.statusMenu?.shareMode == true, self?.pasteboardWatcher?.state.paused == true)
                }, timings: { [weak self] in
                    DiagnosticsTimings(coldLaunchMS: self?.coldLaunchMS, panelShownMS: self?.lastPanelSample?.shownMS,
                                       panelVisibleMS: self?.lastPanelSample?.visibleMS)
                })
            settingsController = SettingsWindowController(session: session)
        }
        settingsController?.present(tab: tab)
    }

    private func updateCaptureProtection() {
        let roots: [NSWindow?] = [settingsController?.window, firstRunController?.window, panel, historyAlerts.window]
        for window in roots.compactMap({ $0 }) {
            SettingsDefaults.applyCaptureProtection(defaults, to: window)
            for sheet in window.sheets { SettingsDefaults.applyCaptureProtection(defaults, to: sheet) }
        }
    }

    private func applyShareMode(_ enabled: Bool) {
        panel?.setShareMode(enabled)
        switch command {
        case .dataDirectory, .benchmark: break
        default: defaults.set(enabled, forKey: Self.shareModeKey)
        }
    }

    private func observeKeyRecovery() {
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.sessionDidBecomeActiveNotification, NSWorkspace.didWakeNotification] {
            workspace.addObserver(self, selector: #selector(retryUnavailableKey), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(retryUnavailableKey),
            name: Notification.Name("com.apple.screenIsUnlocked"), object: nil, suspensionBehavior: .deliverImmediately)
    }

    @objc nonisolated private func retryUnavailableKey(_ notification: Notification) {
        Task { @MainActor [weak self] in await self?.historyModel.retryUnavailableKey() }
    }

    @objc private func openPanel() {
        let start = CACurrentMediaTime()
        Task { _ = await showPanel(start: start) }
    }

    private func showPanel(start: CFTimeInterval, fromHotkey: Bool = false) async -> PanelSample? {
        guard !historyAlerts.isPresenting else { return nil }
        guard let panel else {
            logger.error("Panel prewarming has not completed")
            return nil
        }
        guard !panel.dismissAuthentication() else { return nil }
        // Observe before presenting: the notification can arrive during present().
        let visibility = WindowOcclusionWait(window: panel, visible: true)
        defer { visibility.stop() }
        let presentation = panel.present()
        defer { panel.finishPresenting(presentation) }
        guard panel.isKeyWindow, panel.isVisible else {
            logger.error("Panel did not become key and ordered onscreen; timing discarded")
            return nil
        }
        let shownAt = CACurrentMediaTime()
        let shownMS = (shownAt - start) * 1_000
        visibility.check()
        if fromHotkey { firstRunController?.panelOpenedFromHotkey() }
        let visibleAt = await visibility.wait(deadline: start + 0.5)
        let visibleMS = visibleAt.map { ($0 - start) * 1_000 }
        logger.info("Panel shown_ms: \(shownMS, privacy: .public)")
        if let visibleMS {
            logger.info("Panel visible_ms: \(visibleMS, privacy: .public)")
            logger.info("panel_order_to_visible_ms=\(max(0, visibleMS - shownMS), privacy: .public)")
        } else {
            logger.info("Panel visibility timeout: \(1, privacy: .public)")
        }
        let sample = PanelSample(shownMS: shownMS, visibleMS: visibleMS)
        lastPanelSample = sample
        return sample
    }

    private func benchmark(count: Int) async {
        guard let panel else { return }
        var hideTimeouts = 0
        for _ in 0..<count {
            let hidden = WindowOcclusionWait(window: panel, visible: false)
            panel.orderOut(nil)
            hidden.check()
            let hiddenAt = await hidden.wait(deadline: CACurrentMediaTime() + 0.5)
            hidden.stop()
            guard hiddenAt != nil else {
                // A stale visible state would make the next opening's timing invalid.
                hideTimeouts += 1
                break
            }
            try? await Task.sleep(for: .milliseconds(30))
            guard let sample = await showPanel(start: CACurrentMediaTime()) else { break }
            samples.append(sample)
        }
        panel.orderOut(nil)
        let first = samples.first
        let warm = Array(samples.dropFirst())
        let warmShown = warm.map(\.shownMS)
        let warmVisible = warm.compactMap(\.visibleMS)
        func summary(_ values: [Double], prefix: String) -> String {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return "\(prefix)_p50_ms=nan \(prefix)_p95_ms=nan \(prefix)_max_ms=nan" }
            func percentile(_ fraction: Double) -> Double {
                sorted[max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)]
            }
            return String(format: "\(prefix)_p50_ms=%.3f \(prefix)_p95_ms=%.3f \(prefix)_max_ms=%.3f", percentile(0.5), percentile(0.95), sorted[sorted.count - 1])
        }
        let timeouts = samples.filter { $0.visibleMS == nil }.count
        // Missing visibility samples are nan, never fabricated 500 ms timings.
        print(String(format: "first_shown_ms=%.3f first_visible_ms=%.3f", first?.shownMS ?? .nan, first?.visibleMS ?? .nan),
              "warm_n=\(warm.count) \(summary(warmShown, prefix: "shown")) visible_n=\(warmVisible.count) \(summary(warmVisible, prefix: "visible"))",
              "timeouts=\(timeouts) hide_timeouts=\(hideTimeouts) completed=\(samples.count)/\(count)",
              String(format: "cold_launch_ms=%.3f", coldLaunchMS))
        exit(samples.count == count && timeouts == 0 && hideTimeouts == 0 ? 0 : 1)
    }

    private static func processAgeMS() -> Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0) == 0 else { return .nan }
        let start = info.kp_proc.p_starttime
        let epoch = Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
        return (Date().timeIntervalSince1970 - epoch) * 1_000
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        pasteboardWatcher?.stop()
        shortcuts.stop()
        if let fixtureDomain { defaults.removePersistentDomain(forName: fixtureDomain) }
    }
}
