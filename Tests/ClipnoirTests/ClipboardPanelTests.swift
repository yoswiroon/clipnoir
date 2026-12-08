import AppKit
import Testing
@testable import Clipnoir

@Test @MainActor func clipboardPanelUsesStatusBarWindowLevel() {
    _ = NSApplication.shared
    let panel = ClipboardPanel(model: HistoryModel(), forceUntrusted: true, checkNow: {})

    #expect(ClipboardPanel.windowLevel == .statusBar)
    #expect(panel.level == ClipboardPanel.windowLevel)
}
