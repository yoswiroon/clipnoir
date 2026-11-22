import AppKit
import QuartzCore

/// Bench-only marker for the first refresh after AppKit draws into the panel.
@MainActor
final class PanelFrameProbe: NSView {
    private var link: CADisplayLink?
    private var drawnAt: CFTimeInterval?
    private var refreshedAt: CFTimeInterval?

    init() {
        // Keep the marker inside the panel's drawable area after corner clipping.
        super.init(frame: NSRect(x: 16, y: 1, width: 1, height: 1))
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("PanelFrameProbe requires programmatic setup") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func start() {
        stop()
        drawnAt = nil
        refreshedAt = nil
        guard let window else { return }
        let displayLink = window.displayLink(target: self, selector: #selector(displayLinkFired(_:)))
        link = displayLink
        needsDisplay = true
        displayLink.add(to: .main, forMode: .common)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard link != nil, drawnAt == nil, window?.isKeyWindow == true else { return }
        NSGraphicsContext.current?.cgContext.clear(dirtyRect)
        drawnAt = CACurrentMediaTime()
    }

    @objc private func displayLinkFired(_ displayLink: CADisplayLink) {
        guard let drawnAt, displayLink.timestamp > drawnAt, window?.isKeyWindow == true else { return }
        // timestamp refers to the previous refresh, not to callback delivery time.
        refreshedAt = displayLink.timestamp
        stop()
    }

    func wait(deadline: CFTimeInterval) async -> CFTimeInterval? {
        while link != nil, CACurrentMediaTime() < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
        guard let refreshedAt, refreshedAt <= deadline else { return nil }
        return refreshedAt
    }

    func stop() {
        link?.invalidate()
        link = nil
    }
}
