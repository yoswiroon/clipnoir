import AppKit
import ClipnoirCore
import OSLog
import QuartzCore

@MainActor
final class PasteboardWatcher {
    static let pollInterval: TimeInterval = 0.5
    private struct Work: Sendable {
        let snapshot: PasteboardSnapshot
        let state: CaptureState
        let settings: SecretSettings
        let generation: Int
        let readMS: Double
    }
    private(set) var state: CaptureState
    var onChange: (() -> Void)?
    private let defaults: UserDefaults
    private let model: HistoryModel
    private var changeCount: Int
    private var timer: Timer?
    private let continuation: AsyncStream<Work>.Continuation
    private var worker: Task<Void, Never>?

    init(model: HistoryModel, defaults: UserDefaults = .standard) {
        self.model = model; self.defaults = defaults
        state = CaptureState(paused: defaults.bool(forKey: "capturePaused"))
        // Adopt without reading: a previous paused session's clipboard must stay unrecorded.
        changeCount = NSPasteboard.general.changeCount
        let (stream, continuation) = AsyncStream<Work>.makeStream()
        self.continuation = continuation
        worker = Task.detached {
            let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "capture")
            for await work in stream {
                if Task.isCancelled { break }
                let start = CACurrentMediaTime()
                let result = CapturePolicy.decide(work.snapshot, state: work.state, settings: work.settings) {
                    // RTF is safe on this worker. Never invoke AppKit's WebKit-backed HTML importer.
                    guard let data = work.snapshot.representations.first(where: { $0.type == "public.rtf" })?.data else { return nil }
                    return (try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                        documentAttributes: nil))?.string
                }
                let decision: String
                let reason: String
                var source = "none"
                switch result.decision {
                case .skip(let skipped): decision = "skip"; reason = skipped.rawValue
                case .record(let item):
                    decision = "record"; reason = "none"
                    source = item.secretSource == .appRule ? "appRule" : item.secretSource?.rawValue ?? "none"
                    await model.add(item, secretExpirySeconds: work.settings.secretExpirySeconds, generation: work.generation)
                }
                let elapsed = (CACurrentMediaTime() - start) * 1_000
                logger.info("decision=\(decision, privacy: .public) reason=\(reason, privacy: .public) secret_source=\(source, privacy: .public) read_ms=\(work.readMS, privacy: .public) process_ms=\(elapsed, privacy: .public)")
            }
        }
        let timer = Timer(timeInterval: Self.pollInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.checkNow() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    func stop() { timer?.invalidate(); timer = nil; continuation.finish(); worker?.cancel() }

    func finishForTermination() async {
        timer?.invalidate()
        timer = nil
        continuation.finish()
        await worker?.value
    }
    func setPaused(_ paused: Bool) {
        // Account for a change before changing pause state, including one just before resume.
        checkNow()
        state.paused = paused
        defaults.set(paused, forKey: "capturePaused")
        onChange?()
    }
    func toggleIgnoreNext() {
        // A pending change belongs to the old state, even if polling consumes the skip.
        let shouldArm = !state.ignoreNext
        guard !state.paused || !shouldArm else { return }
        checkNow()
        state.ignoreNext = shouldArm
        onChange?()
    }

    func checkNow() {
        let board = NSPasteboard.general
        let current = board.changeCount
        guard current != changeCount else { return }
        changeCount = current // Advance even when loading, failed, paused or skipped.
        guard model.state == .ready else { return }
        let start = CACurrentMediaTime()
        let createdAt = Date()
        let app = NSWorkspace.shared.frontmostApplication
        let items = board.pasteboardItems ?? []
        let first = items.first
        let reps = (first?.types ?? []).compactMap { type in
            first?.data(forType: type).map { Representation(type: type.rawValue, data: $0) }
        }
        let urls = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL]) ?? []
        let snapshot = PasteboardSnapshot(changeCount: current, representations: reps,
            itemTypes: items.map { $0.types.map(\.rawValue) }, fileURLs: urls,
            sourceApp: SourceApp(bundleID: app?.bundleIdentifier, name: app?.localizedName), createdAt: createdAt)
        let capturedState = state
        // Reserve ignore-next synchronously, before another poll can enqueue a change.
        // Paused changes do not consume it, matching CapturePolicy's rule order.
        if !state.paused && state.ignoreNext { state.ignoreNext = false; onChange?() }
        continuation.yield(Work(snapshot: snapshot, state: capturedState, settings: SecretSettings(defaults: defaults),
                                generation: model.captureGeneration,
                                readMS: (CACurrentMediaTime() - start) * 1_000))
    }
}
