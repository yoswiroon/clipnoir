import AppKit
import Carbon
import ClipnoirCore
import Testing
@testable import Clipnoir

@Test @MainActor func previewHeaderCellSuppliesSpokenTimeWithoutChangingVisibleText() throws {
    let header = CenteredLabel(labelWithString: "Notes · 19 min")
    let cell = try #require(header.cell as? CenteredLabelCell)
    cell.spokenValue = { "Notes, 19 minutes ago" }
    #expect(appKitAttribute(.value, of: cell) as? String == "Notes, 19 minutes ago")
    #expect(header.stringValue == "Notes · 19 min")
}

@Test @MainActor func historyTableCellExposesOneLabelAndKeepsNativeRowSelection() throws {
    let table = NSTableView(frame: NSRect(x: 0, y: 0, width: 260, height: 100))
    let source = AccessibleHistoryTableSource()
    table.headerView = nil
    table.addTableColumn(NSTableColumn(identifier: .init("content")))
    table.dataSource = source
    table.delegate = source
    table.reloadData()
    let cellView = try #require(table.view(atColumn: 0, row: 1, makeIfNecessary: true) as? HistoryRow)
    table.selectRowIndexes(IndexSet(integer: 1), byExtendingSelection: false)

    let rows = try #require(appKitAttribute(.rows, of: table) as? [Any])
    try #require(rows.count == 2)
    let section = try #require(table.accessibilityCell(forColumn: 0, row: 0))
    let sectionChildren = try #require(appKitAttribute(.children, of: section) as? [Any])
    let heading = try #require(sectionChildren.first)
    #expect(appKitAttribute(.role, of: heading) as? String == NSAccessibility.Role.headingRole.rawValue)
    #expect(appKitAttribute(.value, of: heading) as? String == "Pinned")
    let cell = try #require(table.accessibilityCell(forColumn: 0, row: 1))
    let labelMatches = appKitAttribute(.description, of: cell) as? String == "Synthetic AX label 1"
    #expect(labelMatches)
    #expect((appKitAttribute(.children, of: cell) as? [Any])?.isEmpty == true)
    #expect((appKitAttribute(.selected, of: rows[0]) as? NSNumber)?.boolValue == false)
    #expect((appKitAttribute(.selected, of: rows[1]) as? NSNumber)?.boolValue == true)
    cellView.spokenLabel = { "Updated synthetic AX label" }
    let updatedLabelMatches = appKitAttribute(.description, of: cell) as? String == "Updated synthetic AX label"
    #expect(updatedLabelMatches)

    let editor = HistoryLabelEditor(string: "")
    cellView.showEditor(editor)
    let children = try #require(appKitAttribute(.children, of: cell) as? [Any])
    #expect(children.count == 1)
    let editorRole = children.first.flatMap { appKitAttribute(.role, of: $0) } as? String
    #expect(editorRole == NSAccessibility.Role.textField.rawValue)
    cellView.hideEditor(editor)
    #expect((appKitAttribute(.children, of: cell) as? [Any])?.isEmpty == true)
}

@Test @MainActor func shortcutAccessibilityPressRecordsAndEscapeRestoresTheValue() throws {
    let suite = "Clipnoir.AccessibilityRecorderTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let shortcuts = ShortcutSettings(defaults: defaults)
    let button = ShortcutRecorderButton(shortcuts: shortcuts, shortcut: .pauseCapture)
    let cell = try #require(button.cell)
    let savedValue = try #require(button.accessibilityValue() as? String)
    var recordingAnnouncements = 0
    shortcuts.announceRecording = { recordingAnnouncements += 1 }

    #expect(button.accessibilityPerformPress())
    #expect(shortcuts.recording == .pauseCapture)
    #expect(button.accessibilityValue() as? String == ShortcutSettings.recordingPrompt)
    #expect(appKitAttribute(.description, of: cell) as? String == button.accessibilityLabel())
    #expect(appKitAttribute(.value, of: cell) as? String == ShortcutSettings.recordingPrompt)
    #expect(recordingAnnouncements == 1)
    #expect(shortcuts.record(keyCode: UInt16(kVK_Escape), modifiers: []))
    #expect(shortcuts.recording == nil)
    #expect(button.accessibilityValue() as? String == savedValue)
    #expect(appKitAttribute(.value, of: cell) as? String == savedValue)
}

@Test @MainActor func settingsToolbarPublishesTheCurrentTabAsARadioButtonValue() throws {
    _ = NSApplication.shared
    let suite = "Clipnoir.AccessibilityToolbarTests.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let session = SettingsSession(preferences: SettingsPreferences(defaults: defaults),
        shortcuts: ShortcutSettings(defaults: defaults), updates: UpdateCheck(), model: HistoryModel(defaults: defaults),
        alerts: HistoryAlertPresenter(defaults: defaults), fixtureMode: true, forceUntrusted: true,
        showFailure: {}, captureStatus: { (false, false) }, timings: { .init() })
    let controller = SettingsWindowController(session: session)
    let windowChildren = try #require(appKitAttribute(.children, of: controller.window) as? [Any])
    let toolbar = try #require(windowChildren.first { appKitAttribute(.role, of: $0) as? String == NSAccessibility.Role.toolbar.rawValue })
    let children = try #require(appKitAttribute(.children, of: toolbar) as? [Any])
    let entries = children.filter { appKitAttribute(.role, of: $0) as? String == NSAccessibility.Role.radioButton.rawValue }
    #expect(entries.count == SettingsTab.allCases.count)

    func selectedTabs() -> [String] {
        entries.compactMap { item in
            guard (appKitAttribute(.value, of: item) as? NSNumber)?.boolValue == true else { return nil }
            return appKitAttribute(.description, of: item) as? String
        }
    }
    #expect(selectedTabs() == [SettingsTab.general.title])
    let privacyItem = try #require(controller.window.toolbar?.items.first { $0.itemIdentifier.rawValue == SettingsTab.privacy.rawValue })
    let button = try #require(privacyItem.view as? NSButton)
    button.performClick(nil)
    #expect(session.tab == .privacy)
    #expect(selectedTabs() == [SettingsTab.privacy.title])
}

// AppKit's generated table and toolbar nodes implement the attribute API without conforming to NSAccessibilityProtocol.
@MainActor private func appKitAttribute(_ attribute: NSAccessibility.Attribute, of element: Any) -> Any? {
    (element as? NSObject)?.perform(NSSelectorFromString("accessibilityAttributeValue:"), with: attribute.rawValue)?.takeUnretainedValue()
}

@MainActor private final class AccessibleHistoryTableSource: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    func numberOfRows(in tableView: NSTableView) -> Int { 2 }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        if row == 0 {
            let view = NSView()
            let label = CenteredLabel(labelWithString: "Pinned")
            (label.cell as? CenteredLabelCell)?.isAccessibilityHeading = true
            view.addSubview(label)
            return view
        }
        let cell = HistoryRow()
        cell.timeLabel.stringValue = "Now"
        cell.spokenLabel = { "Synthetic AX label \(row)" }
        return cell
    }
}
