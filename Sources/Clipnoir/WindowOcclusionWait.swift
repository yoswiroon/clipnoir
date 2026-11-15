import AppKit
import QuartzCore

/// Records the notification's timestamp, rather than the waiting task's resume time.
@MainActor
final class WindowOcclusionWait: NSObject {
    private let window: NSWindow
    private let visible: Bool
    private var observedAt: CFTimeInterval?

    init(window: NSWindow, visible: Bool) {
        self.window = window
        self.visible = visible
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(occlusionChanged),
                                               name: NSWindow.didChangeOcclusionStateNotification, object: window)
        check()
    }

    @objc private func occlusionChanged(_ notification: Notification) { check() }

    func check() {
        if observedAt == nil, window.occlusionState.contains(.visible) == visible {
            observedAt = CACurrentMediaTime()
        }
    }

    func wait(deadline: CFTimeInterval) async -> CFTimeInterval? {
        while observedAt == nil, CACurrentMediaTime() < deadline {
            // Yield the main actor so AppKit can deliver occlusion notifications.
            try? await Task.sleep(for: .milliseconds(5))
        }
        guard let observedAt, observedAt <= deadline else { return nil }
        return observedAt
    }

    func stop() { NotificationCenter.default.removeObserver(self) }
}
