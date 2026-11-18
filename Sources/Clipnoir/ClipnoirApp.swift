import AppKit
import Carbon
import OSLog
import QuartzCore

@main
@MainActor
struct ClipnoirApp {
    static func main() async {
        let command = DevCommands.parse(Array(CommandLine.arguments.dropFirst()))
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
    init(command: DevCommands.Command) { self.command = command }
    private let historyModel = HistoryModel()
    private var pasteboardWatcher: PasteboardWatcher?
    private var statusItem: NSStatusItem?
    private var hotKey: GlobalHotKey?
    private var panel: ClipboardPanel?
    private struct PanelSample {
        let shownMS: Double
        let visibleMS: Double?
    }
    private var samples: [PanelSample] = []
    private var coldLaunchMS = 0.0
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Clipnoir", category: "perf")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if case .capture(let mode) = command {
            CaptureFixture.run(mode: mode)
            return
        }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "Clipnoir")
        image?.isTemplate = true
        item.button?.image = image
        let menu = NSMenu()
        let open = menu.addItem(withTitle: "Open Clipnoir", action: #selector(openPanel), keyEquivalent: "")
        open.target = self
        let grant = menu.addItem(withTitle: "Grant Accessibility…", action: #selector(grantAccessibility), keyEquivalent: "")
        grant.target = self
        menu.addItem(.separator())
        let quit = menu.addItem(withTitle: "Quit Clipnoir", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        item.menu = menu
        statusItem = item
        switch command {
        case .benchmark: historyModel.installBenchmark()
        case .dataDirectory: break
        default: pasteboardWatcher = PasteboardWatcher(model: historyModel)
        }
        coldLaunchMS = Self.processAgeMS()
        logger.info("Cold launch ms: \(self.coldLaunchMS, privacy: .public)")
        do {
            hotKey = try GlobalHotKey(keyCode: UInt32(kVK_ANSI_V), modifiers: UInt32(optionKey | shiftKey | cmdKey)) { [weak self] start in
                Task { _ = await self?.showPanel(start: start) }
            }
        } catch {
            logger.error("Global hotkey registration failed")
        }
        var benchmarkCount: Int?
        if case .benchmark(let count) = command { benchmarkCount = count }
        // Keep status-item readiness independent of panel construction. This block
        // runs on the next main-loop turn, without ever ordering the panel onscreen.
        let count = benchmarkCount
        DispatchQueue.main.async { [self] in
            var forceUntrusted = false
            if case .dataDirectory(_, let options) = command {
                forceUntrusted = options.forceUntrusted
                if let appearance = options.appearance {
                    NSApp.appearance = NSAppearance(named: appearance == "dark" ? .darkAqua : .aqua)
                }
            }
            let prepared = ClipboardPanel(model: historyModel, forceUntrusted: forceUntrusted) { [weak self] in self?.pasteboardWatcher?.checkNow() }
            prepared.prepareOffscreen()
            panel = prepared
            if let count { Task { await benchmark(count: count) } }
            else {
                Task {
                    if case .dataDirectory(let directory, let options) = command {
                        await historyModel.load(directory: directory)
                        if options.show {
                            _ = await showPanel(start: CACurrentMediaTime())
                            prepared.applyDevOptions(query: options.query, selection: options.selection)
                        }
                    } else { await historyModel.load() }
                }
            }
        }
    }

    @objc private func grantAccessibility() { PasteEngine.prompt() }

    @objc private func openPanel() {
        let start = CACurrentMediaTime()
        Task { _ = await showPanel(start: start) }
    }
    @objc private func quitApp() { NSApplication.shared.terminate(nil) }

    private func showPanel(start: CFTimeInterval) async -> PanelSample? {
        guard let panel else {
            logger.error("Panel prewarming has not completed")
            return nil
        }
        // Observe before presenting: the notification can arrive during present().
        let visibility = WindowOcclusionWait(window: panel, visible: true)
        defer { visibility.stop() }
        panel.present()
        guard panel.isKeyWindow, panel.isVisible else {
            logger.error("Panel did not become key and ordered onscreen; timing discarded")
            return nil
        }
        let shownMS = (CACurrentMediaTime() - start) * 1_000
        visibility.check()
        let visibleAt = await visibility.wait(deadline: start + 0.5)
        let visibleMS = visibleAt.map { ($0 - start) * 1_000 }
        logger.info("Panel shown_ms: \(shownMS, privacy: .public)")
        if let visibleMS {
            logger.info("Panel visible_ms: \(visibleMS, privacy: .public)")
        } else {
            logger.info("Panel visibility timeout: \(1, privacy: .public)")
        }
        return PanelSample(shownMS: shownMS, visibleMS: visibleMS)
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

    func applicationWillTerminate(_ notification: Notification) { pasteboardWatcher?.stop(); hotKey?.invalidate() }
}
