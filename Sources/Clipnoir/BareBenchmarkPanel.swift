import AppKit
import QuartzCore

@MainActor
private final class BarePanelBackground: NSView {
    override var isOpaque: Bool { true }
    override var wantsUpdateLayer: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("BarePanelBackground requires programmatic setup") }

    override func updateLayer() { layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor }
}

@MainActor
final class BareBenchmarkPanel: NSPanel {
    private let defaults: UserDefaults
    let frameProbe = PanelFrameProbe()

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(defaults: UserDefaults) {
        self.defaults = defaults
        let initialFrame = NSRect(origin: .zero, size: ClipboardPanel.defaultSize)
        // Match the clipboard panel's window configuration for the macOS reference.
        super.init(contentRect: initialFrame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = L10n.text("Clipnoir", comment: "Panel window title")
        level = ClipboardPanel.windowLevel
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let background = BarePanelBackground(frame: initialFrame)
        let label = NSTextField(labelWithString: L10n.text("Clipnoir", comment: "Panel window title"))
        label.sizeToFit()
        label.setFrameOrigin(NSPoint(x: (background.bounds.midX - label.frame.width / 2).rounded(),
                                     y: (background.bounds.midY - label.frame.height / 2).rounded()))
        background.addSubview(label)
        background.addSubview(frameProbe)
        contentView = background
        displayIfNeeded()
    }

    func present() -> PanelPresentation {
        let start = CACurrentMediaTime()
        SettingsDefaults.applyCaptureProtection(defaults, to: self)
        let placedFrom = CACurrentMediaTime()
        let cursor = NSEvent.mouseLocation
        if let visible = (NSScreen.screens.first { $0.frame.contains(cursor) } ?? NSScreen.main)?.visibleFrame {
            let origin = SettingsDefaults.position(defaults) == .center
                ? NSPoint(x: (visible.midX - frame.width / 2).rounded(), y: (visible.midY - frame.height / 2).rounded())
                : NSPoint(x: max(visible.minX, min(cursor.x, visible.maxX - frame.width)),
                          y: max(visible.minY, min(cursor.y - frame.height, visible.maxY - frame.height)))
            if origin != frame.origin { setFrameOrigin(origin) }
        }
        let placedAt = CACurrentMediaTime()
        makeKeyAndOrderFront(nil)
        let orderedAt = CACurrentMediaTime()
        return PanelPresentation(id: 0, startedAt: start, layoutMS: (placedFrom - start) * 1_000, resultsMS: 0,
                                 placementMS: (placedAt - placedFrom) * 1_000, orderedAt: orderedAt, shownAt: orderedAt,
                                 orderMS: (orderedAt - placedAt) * 1_000, fullReloads: 0, heightQueries: 0, rowViews: 0)
    }
}
