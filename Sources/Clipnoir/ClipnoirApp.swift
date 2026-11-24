import AppKit
import Carbon
import ClipnoirCore
import OSLog
import QuartzCore

@main
@MainActor
struct ClipnoirApp {
    static func main() async {
        let arguments = Array(CommandLine.arguments.dropFirst())
        let command = DevCommands.parse(arguments)
        if case .dataDirectory(_, let options) = command {
            if let language = options.language { L10n.useFixtureLanguage(language) }
            DisplayAccessibility.shared.simulate(options)
        }
        await DevCommands.runHeadless(command)
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate(command: command, arguments: arguments)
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
    private let captureVisible: Bool
    private lazy var preferences = SettingsPreferences(defaults: defaults)
    private lazy var updates: UpdateCheck = switch command {
    case .normal: UpdateCheck()
    case .dataDirectory(_, let options): UpdateCheck(allowsNetwork: false, fakeVersion: options.fakeUpdate)
    default: UpdateCheck(allowsNetwork: false)
    }
    private let updateAlert: UpdateAlert
    private let terminationDrain = TerminationDrain()
    private var settingsController: SettingsWindowController?
    private var firstRunController: FirstRunWindowController?
    private static let firstRunKey = "firstRunCompleted"
    init(command: DevCommands.Command, arguments: [String]) {
        self.command = command
        let options = if case .dataDirectory(_, let options) = command { options } else { PanelDevOptions() }
        captureVisible = options.captureVisible
        if command.fixtureDirectory != nil || command.isPerformanceRun {
            let suite = "io.github.yoswiroon.clipnoir.fixture.\(UUID().uuidString)"
            guard let isolatedDefaults = UserDefaults(suiteName: suite) else { preconditionFailure("Could not isolate fixture preferences") }
            defaults = isolatedDefaults
            fixtureDomain = suite
        } else {
            defaults = .standard
            fixtureDomain = nil
        }
        historyModel = HistoryModel(defaults: defaults)
        historyAlerts = HistoryAlertPresenter(defaults: defaults, captureVisible: captureVisible)
        shortcuts = ShortcutSettings(defaults: defaults)
        let bundle = Bundle.main
        let target = UpdateInstaller.Target(app: bundle.bundleURL, identifier: bundle.bundleIdentifier,
            version: AppVersion(bundle: bundle).version, relaunchArguments: DevCommands.updateRelaunchArguments(for: command, original: arguments))
        updateAlert = UpdateAlert(defaults: defaults, captureVisible: captureVisible, target: target, fixtureDMG: options.fakeUpdateDMG)
    }
    private var pasteboardWatcher: PasteboardWatcher?
    private var statusMenu: StatusMenu?
    private var failureAlert: HistoryFailureAlert?
    private var panel: ClipboardPanel?
    private static let shareModeKey = "shareMode"
    private struct PanelSample {
        let shownMS: Double
        let firstFrameMS: Double?
        let visibleMS: Double?
        let attemptedOcclusion: Bool
        let orderToVisibleMS: Double?
        let prePresentMS: Double
        let presentation: PanelPresentation
    }
    private var coldLaunchMS = 0.0
    private var lastPanelSample: PanelSample?
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Clipnoir", category: "perf")

    func applicationDidFinishLaunching(_ notification: Notification) {
        let launchCallbackMS = command.isPerformanceRun ? Self.processAgeMS() : nil
        if case .capture(let mode) = command {
            CaptureFixture.run(mode: mode)
            return
        }
        // An empty database from a previous launch is still an existing install.
        let existingStore = if case .normal = command { HistoryStore.exists(in: HistoryStore.defaultDirectory()) } else { false }
        switch command {
        case .benchmark(let options) where options.directory == nil && !options.referenceBare: historyModel.installBenchmark()
        case .benchmark, .benchmarkLaunch, .benchmarkPaste, .dataDirectory: break
        default: pasteboardWatcher = PasteboardWatcher(model: historyModel, defaults: defaults)
        }
        let shareMode = switch command {
        case .dataDirectory(_, let options): options.shareMode
        case .benchmark, .benchmarkLaunch, .benchmarkPaste: false
        default: defaults.bool(forKey: Self.shareModeKey)
        }
        failureAlert = HistoryFailureAlert(model: historyModel, alerts: historyAlerts)
        let menu = StatusMenu(model: historyModel, alerts: historyAlerts, watcher: pasteboardWatcher, shareMode: shareMode,
            openPanel: { [weak self] in self?.openPanel() },
            shareModeChanged: { [weak self] enabled in self?.applyShareMode(enabled) },
            showFailure: { [weak self] in self?.failureAlert?.show() },
            openSettings: { [weak self] in self?.openSettings() },
            closePanel: { [weak self] in
                if let panel = self?.panel, panel.isVisible { panel.orderOut(nil) }
            }, updates: updates, showUpdate: { [weak self] in self?.updateAlert.show($0) })
        statusMenu = menu
        if !command.isPerformanceRun {
            registerShortcuts()
            observeKeyRecovery()
        }
        coldLaunchMS = Self.processAgeMS()
        logger.info("Cold launch ms: \(self.coldLaunchMS, privacy: .public)")
        if case .normal = command {
            preferences.updateCheckChanged = { [weak self] in
                guard let self else { return }
                updates.configure(enabled: preferences.checkForUpdates)
            }
            updates.configure(enabled: preferences.checkForUpdates)
        }
        DisplayAccessibility.shared.onChange = { [weak self] in
            self?.panel?.updateDisplayAccessibility()
            self?.historyAlerts.window?.contentView?.needsDisplay = true
            self?.updateAlert.window?.contentView?.needsDisplay = true
        }
        // Keep status-item readiness independent of panel construction. This block
        // runs on the next main-loop turn, without ever ordering the panel onscreen.
        DispatchQueue.main.async { [self] in
            if case .benchmark(let options) = command, options.referenceBare {
                let bare = BareBenchmarkPanel(defaults: defaults)
                Task { await benchmark(options, bare: bare) }
                return
            }
            var forceUntrusted = false
            var revealWithoutAuth = false
            if case .dataDirectory(_, let options) = command {
                forceUntrusted = options.forceUntrusted
                revealWithoutAuth = options.revealWithoutAuth
                if options.appearance != nil || options.simulateIncreaseContrast {
                    let systemIsDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    NSApp.appearance = DisplayAccessibility.shared.appearance(
                        dark: options.appearance.map { $0 == "dark" } ?? systemIsDark)
                }
            }
            let prepared = ClipboardPanel(model: historyModel, forceUntrusted: forceUntrusted, revealWithoutAuth: revealWithoutAuth,
                                          shareMode: menu.shareMode, openShortcut: shortcuts.active[.openPanel],
                                          shareShortcut: shortcuts.active[.shareMode], defaults: defaults, captureVisible: captureVisible,
                                          showSettings: { [weak self] in self?.openSettings() }) {
                [weak self] in self?.pasteboardWatcher?.checkNow()
            }
            prepared.prepareOffscreen()
            panel = prepared
            if let launchCallbackMS { Task { await runPerformanceCommand(launchCallbackMS: launchCallbackMS, panel: prepared) } }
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
            // Carbon can intercept a custom global binding before its key event reaches the window.
            if NSApp.isActive, let window = NSApp.keyWindow as? any WindowShortcutHandling,
               let binding = shortcuts.active[action], window.handleWindowShortcut(binding, isRepeat: false) { return }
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
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(inputSourceChanged),
            name: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String), object: nil)
    }

    @objc nonisolated private func inputSourceChanged(_ notification: Notification) {
        Task { @MainActor [weak self] in self?.shortcuts.inputSourceChanged() }
    }

    private func updateShortcutLabels() {
        statusMenu?.setShortcuts(shortcuts.active)
        panel?.setShortcuts(shortcuts.active)
    }

    private func openFirstRun(fixture: FirstRunFixture? = nil, forceUntrusted: Bool = false) {
        let controller = FirstRunWindowController(preferences: preferences, shortcuts: shortcuts, fixtureMode: fixtureDomain != nil,
            captureVisible: captureVisible,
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
            let forceUntrusted: Bool
            if case .dataDirectory(_, let options) = command { forceUntrusted = options.forceUntrusted }
            else { forceUntrusted = false }
            let session = SettingsSession(preferences: preferences, shortcuts: shortcuts, updates: updates, model: historyModel,
                alerts: historyAlerts, fixtureMode: fixtureDomain != nil, forceUntrusted: forceUntrusted, captureVisible: captureVisible,
                showFailure: { [weak self] in self?.failureAlert?.show() },
                captureStatus: { [weak self] in
                    (self?.statusMenu?.shareMode == true, self?.pasteboardWatcher?.state.paused == true)
                }, timings: { [weak self] in
                    DiagnosticsTimings(coldLaunchMS: self?.coldLaunchMS, panelShownMS: self?.lastPanelSample?.shownMS,
                                       panelVisibleMS: self?.lastPanelSample?.visibleMS)
                }, showUpdate: { [weak self] in self?.updateAlert.show($0) })
            settingsController = SettingsWindowController(session: session)
        }
        settingsController?.present(tab: tab)
    }

    private func updateCaptureProtection() {
        let roots: [NSWindow?] = [settingsController?.window, firstRunController?.window, panel, historyAlerts.window, updateAlert.window]
        for window in roots.compactMap({ $0 }) {
            SettingsDefaults.applyCaptureProtection(defaults, to: window, captureVisible: captureVisible)
            for sheet in window.sheets {
                SettingsDefaults.applyCaptureProtection(defaults, to: sheet, captureVisible: captureVisible)
            }
        }
    }

    private func applyShareMode(_ enabled: Bool) {
        panel?.setShareMode(enabled)
        switch command {
        case .dataDirectory, .benchmark, .benchmarkLaunch, .benchmarkPaste: break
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

    private func showPanel(start: CFTimeInterval, fromHotkey: Bool = false, frameProbe: PanelFrameProbe? = nil,
                           bare: BareBenchmarkPanel? = nil) async -> PanelSample? {
        guard !historyAlerts.isPresenting else { return nil }
        let window: NSPanel
        let present: () -> PanelPresentation
        let historyPanel = bare == nil ? panel : nil
        if let bare {
            window = bare
            present = bare.present
        } else if let historyPanel {
            guard !historyPanel.dismissAuthentication() else { return nil }
            window = historyPanel
            present = historyPanel.present
        } else {
            logger.error("Panel prewarming has not completed")
            return nil
        }
        // Observe before presenting: the notification can arrive during present().
        let previouslyVisible = frameProbe != nil && window.occlusionState.contains(.visible)
        let visibility = previouslyVisible ? nil : WindowOcclusionWait(window: window, visible: true)
        defer { visibility?.stop() }
        let presentation = present()
        defer { historyPanel?.finishPresenting(presentation.id) }
        guard window.isKeyWindow, window.isVisible else {
            logger.error("Panel did not become key and ordered onscreen; timing discarded")
            return nil
        }
        let shownMS = (presentation.shownAt - start) * 1_000
        visibility?.check()
        frameProbe?.start()
        defer { frameProbe?.stop() }
        if fromHotkey { firstRunController?.panelOpenedFromHotkey() }
        let deadline = start + 0.5
        let visibleAt = await visibility?.wait(deadline: deadline)
        if frameProbe != nil, visibility != nil { historyPanel?.finishPresenting(presentation.id) }
        let firstFrameAt = await frameProbe?.wait(deadline: deadline)
        let firstFrameMS = firstFrameAt.map { ($0 - start) * 1_000 }
        let visibleMS = visibleAt.map { ($0 - start) * 1_000 }
        let orderToVisibleMS = visibleAt.map { max(0, ($0 - presentation.orderedAt) * 1_000) }
        let prePresentMS = (presentation.startedAt - start) * 1_000
        logger.info("Panel shown_ms: \(shownMS, privacy: .public)")
        logger.info("panel_pre_present_ms=\(prePresentMS, privacy: .public)")
        if let visibleMS, let orderToVisibleMS {
            logger.info("Panel visible_ms: \(visibleMS, privacy: .public)")
            logger.info("panel_order_to_visible_ms=\(orderToVisibleMS, privacy: .public)")
        } else if previouslyVisible {
            logger.info("panel_occlusion_stale=\(1, privacy: .public)")
        } else {
            logger.info("Panel visibility timeout: \(1, privacy: .public)")
        }
        if let firstFrameMS { logger.info("panel_first_frame_ms=\(firstFrameMS, privacy: .public)") }
        let sample = PanelSample(shownMS: shownMS, firstFrameMS: firstFrameMS, visibleMS: visibleMS,
                                 attemptedOcclusion: visibility != nil, orderToVisibleMS: orderToVisibleMS,
                                 prePresentMS: prePresentMS, presentation: presentation)
        lastPanelSample = sample
        return sample
    }

    private func runPerformanceCommand(launchCallbackMS: Double, panel: ClipboardPanel) async {
        if let directory = command.fixtureDirectory {
            guard HistoryStore.exists(in: directory) else { exit(1) }
            await historyModel.load(directory: directory)
            guard historyModel.state == .ready else { exit(1) }
        }

        switch command {
        case .benchmarkLaunch(_, let sampleFootprint):
            let historyReadyMS = Self.processAgeMS()
            Self.emit(String(format: "launch_callback_ms=%.3f launch_status_ms=%.3f history_ready_ms=%.3f items=%d capture_poll_ms=%.3f",
                             launchCallbackMS, coldLaunchMS, historyReadyMS, historyModel.index.count,
                             PasteboardWatcher.pollInterval * 1_000))
            if sampleFootprint {
                try? await Task.sleep(for: .seconds(10))
                guard !panel.isVisible else { exit(1) }
                Self.emit("physical_footprint_bytes=\(Self.processUsage()?.ri_phys_footprint ?? 0)")
                // Leave the process alive for the script's external footprint sample.
                try? await Task.sleep(for: .seconds(5))
            }
            exit(0)
        case .benchmark(let options):
            await benchmark(options)
        case .benchmarkPaste:
            await benchmarkPaste(panel: panel)
        default: return
        }
    }

    private func benchmark(_ options: DevCommands.PanelBenchmark, bare: BareBenchmarkPanel? = nil) async {
        let count = options.count
        let idle = options.idleSeconds
        guard let initialApp = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              initialApp != getpid(), let window: NSPanel = bare ?? panel,
              let frameProbe = bare?.frameProbe ?? panel?.installFrameProbe() else { exit(1) }
        var samples: [PanelSample] = []
        var details: [String] = []
        var hideTimeouts = 0
        var focusChanges = 0
        // Start the long wait after a real presentation and dismissal.
        if idle > 0 {
            guard await showPanel(start: CACurrentMediaTime(), bare: bare) != nil,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == initialApp else { exit(1) }
        }
        for iteration in 1...count {
            let hidden = WindowOcclusionWait(window: window, visible: false)
            let dismissStart = CACurrentMediaTime()
            window.orderOut(nil)
            let dismissReturned = CACurrentMediaTime()
            hidden.check()
            let hiddenAt = await hidden.wait(deadline: CACurrentMediaTime() + 0.5)
            hidden.stop()
            if hiddenAt == nil { hideTimeouts += 1 }
            guard !window.isVisible, !window.isKeyWindow else { break }

            let beforeIdle = idle > 0 ? Self.processUsage() : nil
            let idleStart = CACurrentMediaTime()
            try? await Task.sleep(for: idle > 0 ? .seconds(idle) : .milliseconds(30))
            let afterIdle = idle > 0 ? Self.processUsage() : nil
            var idleDetail = ""
            if let beforeIdle, let afterIdle {
                let cpuNS = (afterIdle.ri_user_time - beforeIdle.ri_user_time) + (afterIdle.ri_system_time - beforeIdle.ri_system_time)
                idleDetail += String(format: " idle_cpu_ms=%.3f", Double(cpuNS) / 1_000_000)
                idleDetail += " idle_interrupt_wakeups=\(afterIdle.ri_interrupt_wkups - beforeIdle.ri_interrupt_wkups)"
                idleDetail += " idle_package_wakeups=\(afterIdle.ri_pkg_idle_wkups - beforeIdle.ri_pkg_idle_wkups)"
            }
            let start = CACurrentMediaTime()
            // Use the same task hop as the registered hotkey callback.
            let sample = await Task { await showPanel(start: start, frameProbe: frameProbe, bare: bare) }.value
            guard let sample else { break }
            samples.append(sample)
            let frontmost = NSWorkspace.shared.frontmostApplication?.processIdentifier
            if frontmost != initialApp { focusChanges += 1 }
            let steps = sample.presentation
            var detail = String(format: "sample=%d idle_ms=%.3f shown_ms=%.3f first_frame_ms=%.3f visible_ms=%.3f pre_present_ms=%.3f layout_ms=%.3f results_ms=%.3f placement_ms=%.3f order_ms=%.3f focus_ms=%.3f order_to_visible_ms=%.3f",
                                iteration, (start - idleStart) * 1_000, sample.shownMS, sample.firstFrameMS ?? .nan,
                                sample.visibleMS ?? .nan, sample.prePresentMS,
                                steps.layoutMS, steps.resultsMS, steps.placementMS, steps.orderMS, steps.focusMS,
                                sample.orderToVisibleMS ?? .nan)
            let dismissMS = hiddenAt.map { (max(dismissReturned, $0) - dismissStart) * 1_000 }
            detail += String(format: " dismiss_ms=%.3f dismiss_call_ms=%.3f", dismissMS ?? .nan, (dismissReturned - dismissStart) * 1_000)
            detail += " occlusion_stale=\(sample.attemptedOcclusion ? 0 : 1)"
            detail += " full_reloads=\(steps.fullReloads) height_queries=\(steps.heightQueries) row_views=\(steps.rowViews)"
            details.append(detail + idleDetail)
        }
        window.orderOut(nil)
        for detail in details { Self.emit(detail) }
        let first = samples.first
        let measured = idle > 0 ? samples[...] : samples.dropFirst()
        let shown = measured.map(\.shownMS)
        let frames = measured.compactMap(\.firstFrameMS)
        let visible = measured.compactMap(\.visibleMS)
        func summary(_ values: [Double], prefix: String) -> String {
            let sorted = values.sorted()
            guard !sorted.isEmpty else { return "\(prefix)_p50_ms=nan \(prefix)_p95_ms=nan \(prefix)_max_ms=nan" }
            func percentile(_ fraction: Double) -> Double {
                sorted[max(0, Int(ceil(Double(sorted.count) * fraction)) - 1)]
            }
            return String(format: "\(prefix)_p50_ms=%.3f \(prefix)_p95_ms=%.3f \(prefix)_max_ms=%.3f", percentile(0.5), percentile(0.95), sorted[sorted.count - 1])
        }
        let timeouts = samples.filter { $0.attemptedOcclusion && $0.visibleMS == nil }.count
        let staleOcclusions = measured.filter { !$0.attemptedOcclusion }.count
        // Missing visibility samples are nan, never fabricated 500 ms timings.
        let firstLine = String(format: "first_shown_ms=%.3f first_visible_ms=%.3f", first?.shownMS ?? .nan, first?.visibleMS ?? .nan)
        let mode = idle > 0 ? "idle_n" : "warm_n"
        let counts = "\(mode)=\(measured.count) \(summary(shown, prefix: "shown")) first_frame_n=\(frames.count) \(summary(frames, prefix: "first_frame")) visible_n=\(visible.count) \(summary(visible, prefix: "visible"))"
        let completion = "timeouts=\(timeouts) stale_occlusions=\(staleOcclusions) hide_timeouts=\(hideTimeouts) focus_changes=\(focusChanges) completed=\(samples.count)/\(count) items=\(historyModel.index.count)"
        Self.emit([firstLine, counts, completion, String(format: "cold_launch_ms=%.3f", coldLaunchMS)].joined(separator: " "))
        // Visibility notifications are diagnostic. Require a first frame for every measured open.
        exit(samples.count == count && frames.count == measured.count && focusChanges == 0 ? 0 : 1)
    }

    private func benchmarkPaste(panel: ClipboardPanel) async {
        guard PasteEngine.trusted,
              let target = NSWorkspace.shared.frontmostApplication, target.bundleIdentifier == "com.apple.TextEdit",
              historyModel.index.count > 0 else { exit(1) }
        guard let sample = await showPanel(start: CACurrentMediaTime()), sample.visibleMS != nil,
              panel.isKeyWindow, NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier,
              let enter = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: CACurrentMediaTime(),
                                           windowNumber: panel.windowNumber, context: nil, characters: "\r",
                                           charactersIgnoringModifiers: "\r", isARepeat: false, keyCode: UInt16(kVK_Return)) else { exit(1) }
        var timing: PasteEngine.BenchmarkTiming?
        panel.pasteBenchmark = (target.processIdentifier, { timing = $0 })
        let dispatchedAt = CACurrentMediaTime()
        panel.sendEvent(enter)
        let deadline = CACurrentMediaTime() + 1
        while timing == nil, CACurrentMediaTime() < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        guard let timing else { exit(1) }
        Self.emit(String(format: "enter_to_post_ms=%.3f key_dispatch_ms=%.3f key_to_write_ms=%.3f pasteboard_write_ms=%.3f paste_dismiss_ms=%.3f event_post_ms=%.3f event_setup_ms=%.3f cg_event_post_ms=%.3f",
                         (timing.postedAt - timing.acceptedAt) * 1_000, (timing.acceptedAt - dispatchedAt) * 1_000,
                         (timing.writeStartedAt - timing.acceptedAt) * 1_000, (timing.writeEndedAt - timing.writeStartedAt) * 1_000,
                         (timing.postStartedAt - timing.writeEndedAt) * 1_000, (timing.postedAt - timing.postStartedAt) * 1_000,
                         (timing.eventsStartedAt - timing.postStartedAt) * 1_000, (timing.postedAt - timing.eventsStartedAt) * 1_000))
        exit(0)
    }

    private static func emit(_ line: String) {
        FileHandle.standardOutput.write(Data((line + "\n").utf8))
    }

    private static func processUsage() -> rusage_info_v0? {
        var usage = rusage_info_v0()
        let status = withUnsafeMutablePointer(to: &usage) { pointer in
            pointer.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V0, $0)
            }
        }
        return status == 0 ? usage : nil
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

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        terminationDrain.start(drain: { [self] in
            shortcuts.stop()
            await updateAlert.finishForTermination()
            await pasteboardWatcher?.finishForTermination()
            await historyModel.finishForTermination()
        }, reply: {
            sender.reply(toApplicationShouldTerminate: true)
        })
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        DistributedNotificationCenter.default().removeObserver(self)
        pasteboardWatcher?.stop()
        if let fixtureDomain { defaults.removePersistentDomain(forName: fixtureDomain) }
    }
}
