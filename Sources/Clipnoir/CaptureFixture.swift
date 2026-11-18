import AppKit

@MainActor
enum CaptureFixture {
    private static var fixture: ClipboardPanel?
    static func run(mode: String) {
        guard let screen = NSScreen.main, let primary = NSScreen.screens.first else {
            print("frame=unavailable")
            exit(1)
        }
        let panel = ClipboardPanel(model: HistoryModel(), checkNow: {})
        // Borderless makes the entire reported rectangle a pixel-test surface.
        panel.styleMask = [.borderless, .nonactivatingPanel]
        panel.sharingType = mode == "none" ? .none : .readOnly
        panel.isOpaque = true
        panel.hasShadow = false
        panel.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1)
        let view = NSView()
        view.wantsLayer = true
        view.layer?.backgroundColor = NSColor(srgbRed: 1, green: 0, blue: 1, alpha: 1).cgColor
        panel.contentView = view
        let rect = NSRect(x: (screen.frame.midX - 360).rounded(), y: (screen.frame.midY - 230).rounded(), width: 720, height: 460)
        panel.setFrame(rect, display: true)
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        fixture = panel
        let top = primary.frame.maxY - rect.maxY
        print("frame=\(Int(rect.minX)),\(Int(top)),\(Int(rect.width)),\(Int(rect.height))")
        fflush(stdout)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { exit(0) }
    }
}
