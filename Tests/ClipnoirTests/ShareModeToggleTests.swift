import AppKit
import Testing
@testable import Clipnoir

@Test @MainActor func shareModeToggleUpdatesMenuAndGlyph() throws {
    _ = NSApplication.shared
    var changes: [Bool] = []
    let status = StatusMenu(model: HistoryModel(), alerts: HistoryAlertPresenter(), watcher: nil,
                            shareMode: false, statusBar: nil, openPanel: {},
                            shareModeChanged: { changes.append($0) }, showFailure: {})
    let share = try #require(status.menu.item(at: 1))
    let normalGlyph = try #require(status.button.image)
    #expect(share.state == .off)
    #expect(normalGlyph.isTemplate)

    status.menu.performActionForItem(at: 1)
    let amberGlyph = try #require(status.button.image)
    #expect(share.state == .on)
    #expect(amberGlyph !== normalGlyph)
    #expect(!amberGlyph.isTemplate)
    #expect(status.button.accessibilityLabel() == "Clipnoir, share mode on")
    #expect(changes == [true])

    status.toggleShareMode(source: .hotkey)
    #expect(share.state == .off)
    #expect(status.button.image === normalGlyph)
    #expect(status.button.accessibilityLabel() == "Clipnoir")
    #expect(changes == [true, false])
}
