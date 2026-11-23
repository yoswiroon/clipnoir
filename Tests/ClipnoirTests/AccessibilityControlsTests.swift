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

@Test @MainActor func historyAlertsSizeTheirIconsAndOutlineTheCautionBadge() throws {
    _ = NSApplication.shared
    for caution in [false, true] {
        let panel = HistoryAlertPanel(title: "Fixture", message: "Fixture",
            actions: [.init(choice: .cancel, title: "Cancel")], defaultChoice: .cancel, caution: caution)
        let surface = try #require(panel.contentView)
        let icon = try #require(surface.subviews.compactMap { $0 as? NSImageView }.first)
        let iconSize = NSSize(width: 48, height: 48)
        #expect(icon.frame.size == iconSize)
        #expect(icon.imageScaling == .scaleProportionallyUpOrDown)
        #expect(icon.frame.midX == surface.bounds.midX)

        let box = surface.subviews.compactMap { $0 as? NSBox }.first
        if caution {
            #expect(icon.image?.isTemplate == true)
            #expect(icon.contentTintColor == .labelColor)
            let outline = try #require(box)
            let badge = try #require(outline.contentView?.subviews.compactMap { $0 as? NSImageView }.first)
            let badgeFrame = badge.convert(badge.bounds, to: surface)
            #expect(badgeFrame.size == NSSize(width: 24, height: 24))
            #expect(badgeFrame.maxX == icon.frame.maxX + 4)
            #expect(badgeFrame.minY == icon.frame.minY - 4)
            #expect(outline.frame == badgeFrame.insetBy(dx: -2, dy: -2))
            #expect(outline.fillColor == .textBackgroundColor)
        } else {
            #expect(box == nil)
        }
    }
}

@Test(arguments: [false, true])
@MainActor func historyAlertLabelsAreNonSelectableAndExposeTheirText(caution: Bool) throws {
    _ = NSApplication.shared
    let title = "Fixture alert"
    let message = "Fixture message"
    let panel = HistoryAlertPanel(title: title, message: message,
        actions: [.init(choice: .cancel, title: "Cancel")], defaultChoice: .cancel,
        caution: caution, attached: caution)
    let surface = try #require(panel.contentView)
    let labels = surface.subviews.compactMap { $0 as? NSTextField }
    #expect(labels.map(\.stringValue) == [title, message])
    #expect(labels.map { $0.accessibilityLabel() } == [title, message])
    #expect(labels.allSatisfy { !$0.isSelectable })
}

@Test @MainActor func panelOmitsEmptySectionsAndKeepsVisibleSelectionIndexes() async throws {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await SyntheticHistory.seed(directory, extraPins: 18)
    let model = HistoryModel()
    await model.load(directory: directory)
    let panel = ClipboardPanel(model: model, forceUntrusted: true, checkNow: {})
    let content = try #require(panel.contentView)
    func find<View: NSView>(_ type: View.Type, in view: NSView) -> View? {
        (view as? View) ?? view.subviews.lazy.compactMap { find(type, in: $0) }.first
    }
    let table = try #require(find(NSTableView.self, in: content))
    func groupRows() -> [Int] {
        (0..<table.numberOfRows).filter { panel.tableView(table, isGroupRow: $0) }
    }

    let firstHistory = model.index.results().pinned.count + 2
    #expect(groupRows() == [0, firstHistory - 1])
    #expect(table.selectedRow == firstHistory)
    let scroll = try #require(table.enclosingScrollView)
    let viewport = table.visibleRect
    let topRow = table.row(at: NSPoint(x: viewport.midX, y: viewport.minY))
    try #require(topRow > 0)
    #expect(viewport.minY == table.rect(ofRow: topRow).minY)
    #expect(table.rect(ofRow: topRow - 1).minY + viewport.height < table.rect(ofRow: firstHistory).maxY)
    #expect(viewport.contains(table.rect(ofRow: firstHistory)))
    #expect(table.rect(ofRow: firstHistory - 2).height == 24)
    #expect(table.rect(ofRow: firstHistory).height == 28)
    let item = try #require(table.accessibilityCell(forColumn: 0, row: firstHistory) as? NSObject)
    let actions = item.perform(NSSelectorFromString("accessibilityActionNames"))?.takeUnretainedValue() as? [String]
    #expect(actions?.contains(NSAccessibility.Action.showMenu.rawValue) == true)
    let up = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
        timestamp: 0, windowNumber: panel.windowNumber, context: nil, characters: "", charactersIgnoringModifiers: "",
        isARepeat: false, keyCode: UInt16(kVK_UpArrow)))
    panel.sendEvent(up)
    #expect(table.selectedRow == firstHistory - 2)

    panel.applyDevOptions(query: "zoom", selection: nil)
    #expect(table.numberOfRows == 2)
    #expect(groupRows() == [0])
    #expect(table.selectedRow == 1)
    #expect(!panel.tableView(table, shouldSelectRow: 0))
    #expect(panel.tableView(table, shouldSelectRow: 1))
    panel.applyDevOptions(query: nil, selection: 0)
    #expect(table.selectedRow == 1)

    panel.applyDevOptions(query: "planning", selection: 0)
    #expect(table.numberOfRows == 1)
    #expect(groupRows().isEmpty)
    #expect(table.selectedRow == 0)
    #expect(scroll.contentView.bounds.minY == 0)

    panel.applyDevOptions(query: "", selection: nil)
    let segments = try #require(find(NSSegmentedControl.self, in: content))
    segments.selectedSegment = TypeFilter.images.rawValue
    segments.sendAction(segments.action, to: segments.target)
    #expect(table.numberOfRows > 0)
    #expect(groupRows().isEmpty)
    #expect(table.selectedRow == 0)

    panel.applyDevOptions(query: "no-fixture-result", selection: nil)
    #expect(table.numberOfRows == 0)
    #expect(table.selectedRow == -1)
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

@Test @MainActor func shortcutDisplayUsesThePhysicalKeyInsteadOfEventText() throws {
    let expected = try #require(ShortcutAction.openPanel.defaultBinding)
    let glyph = try #require(expected.keycaps.last)
    for character in ["c", "แ"] {
        let event = try #require(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.shift, .command],
                                                 timestamp: 0, windowNumber: 0, context: nil, characters: character,
                                                 charactersIgnoringModifiers: character, isARepeat: false, keyCode: UInt16(kVK_ANSI_C)))
        let binding = ShortcutBinding(event)
        #expect(binding == expected)
        #expect(binding.keycaps == ["⇧", "⌘", glyph])
        #expect(binding.display == "⇧⌘\(glyph)")
        let item = NSMenuItem()
        binding.setKeyEquivalent(on: item)
        #expect(item.keyEquivalent == (glyph.count == 1 ? glyph.lowercased() : ""))
        #expect(item.keyEquivalentModifierMask == [.shift, .command])
    }
    #expect(ShortcutAction.shareMode.defaultBinding?.display == "⌃⇧⌘\(glyph)")
}

@Test @MainActor func shortcutGlyphsTranslateBundledASCIICapableLayouts() throws {
    for (layout, code, glyph) in [("German", kVK_ANSI_Y, "Z"), ("French", kVK_ANSI_Q, "A"), ("Dvorak", kVK_ANSI_C, "J")] {
        let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(layout)"] as CFDictionary
        let sources = try #require(TISCreateInputSourceList(filter, true)?.takeRetainedValue())
        try #require(CFArrayGetCount(sources) == 1)
        let source = Unmanaged<TISInputSource>.fromOpaque(CFArrayGetValueAtIndex(sources, 0)).takeUnretainedValue()
        let binding = ShortcutBinding(keyCode: UInt16(code), modifiers: .command)
        #expect(binding.keyGlyph(in: source) == glyph)
    }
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
    let window = controller.window
    window.contentView?.superview?.layoutSubtreeIfNeeded()
    let windowChildren = try #require(appKitAttribute(.children, of: window) as? [Any])
    let toolbarView = try #require(windowChildren.compactMap { $0 as? NSView }
        .first { appKitAttribute(.role, of: $0) as? String == NSAccessibility.Role.toolbar.rawValue })
    let children = try #require(appKitAttribute(.children, of: toolbarView) as? [Any])
    let entries = children.filter { appKitAttribute(.role, of: $0) as? String == NSAccessibility.Role.radioButton.rawValue }
    #expect(entries.count == SettingsTab.allCases.count)

    func selectedTabs() -> [String] {
        entries.compactMap { item in
            guard (appKitAttribute(.value, of: item) as? NSNumber)?.boolValue == true else { return nil }
            return appKitAttribute(.description, of: item) as? String
        }
    }

    let items = try #require(window.toolbar?.items)
    #expect(items.map(\.label) == SettingsTab.allCases.map(\.title))
    let toolbarFrame = toolbarView.convert(toolbarView.bounds, to: nil)
    let toolbarParent = try #require(toolbarView.superview)
    for item in items {
        let button = try #require(item.view as? NSButton)
        let container = try #require(button.superview)
        let buttonFrame = button.convert(button.bounds, to: nil)
        let itemFrame = container.convert(container.bounds, to: nil)
        #expect(button.visibleRect == button.bounds)
        #expect(toolbarFrame.contains(buttonFrame))
        #expect(itemFrame.contains(buttonFrame))
        #expect(buttonFrame.minX == itemFrame.minX && buttonFrame.maxX == itemFrame.maxX)
        #expect(!button.mouseDownCanMoveWindow)
        let inset = buttonFrame.insetBy(dx: 2, dy: 2)
        for point in [NSPoint(x: inset.minX, y: inset.minY), NSPoint(x: inset.maxX, y: inset.minY)] {
            let hit = toolbarView.hitTest(toolbarParent.convert(point, from: nil))
            #expect(hit === button || hit?.isDescendant(of: button) == true)
        }
    }

    #expect(selectedTabs() == [SettingsTab.general.title])
    let privacyItem = try #require(items.first { $0.itemIdentifier.rawValue == SettingsTab.privacy.rawValue })
    let privacyButton = try #require(privacyItem.view as? NSButton)
    privacyButton.performClick(nil)
    #expect(session.tab == .privacy)
    #expect(selectedTabs() == [SettingsTab.privacy.title])
}

@Test @MainActor func emptyPanelExposesItsShortcutHintAsStaticText() async throws {
    _ = NSApplication.shared
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = HistoryModel()
    await model.load(directory: directory)
    let shortcut = try #require(ShortcutAction.openPanel.defaultBinding)
    let panel = ClipboardPanel(model: model, forceUntrusted: true, openShortcut: shortcut, checkNow: {})
    let hint = L10n.text("Open Clipnoir with \(shortcut.display)", comment: "Empty history keyboard shortcut hint")
    func label(in view: NSView) -> NSTextField? {
        if let field = view as? NSTextField, field.stringValue.contains(hint) { return field }
        return view.subviews.lazy.compactMap { label(in: $0) }.first
    }
    let content = try #require(panel.contentView)
    let field = try #require(label(in: content))
    let cell = try #require(field.cell)
    #expect(!field.isSelectable)
    #expect(appKitAttribute(.role, of: cell) as? String == NSAccessibility.Role.staticText.rawValue)
    #expect((appKitAttribute(.value, of: cell) as? String)?.contains(hint) == true)
}

@Test @MainActor func filePreviewPathIsNonSelectableStaticText() throws {
    _ = NSApplication.shared
    let url = URL(fileURLWithPath: "/fixture/folder/file.txt")
    let scroll = FilePreview.make(urls: [url], bounds: NSRect(x: 0, y: 0, width: 320, height: 240),
                                  singleFileSize: nil, sizeString: { _ in "" })
    let document = try #require(scroll.documentView)
    let path = try #require(document.subviews.compactMap { $0 as? NSTextField }.first { $0.stringValue == url.path })
    let cell = try #require(path.cell)
    #expect(!path.isSelectable)
    #expect(appKitAttribute(.role, of: cell) as? String == NSAccessibility.Role.staticText.rawValue)
    #expect(appKitAttribute(.value, of: cell) as? String == url.path)
}

@Test(arguments: SettingsTab.allCases)
@MainActor func settingsControlsExposeTheirRowNames(tab: SettingsTab) throws {
    _ = NSApplication.shared
    let suite = "Clipnoir.AccessibleSettings.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defer { defaults.removePersistentDomain(forName: suite) }
    let session = SettingsSession(preferences: SettingsPreferences(defaults: defaults),
        shortcuts: ShortcutSettings(defaults: defaults), updates: UpdateCheck(), model: HistoryModel(defaults: defaults),
        alerts: HistoryAlertPresenter(defaults: defaults), fixtureMode: true, forceUntrusted: true,
        showFailure: {}, captureStatus: { (false, false) }, timings: { .init() })
    session.tab = tab
    let controller = SettingsWindowController(session: session)
    let host = try #require(controller.window.contentView)
    host.layoutSubtreeIfNeeded()
    controller.window.displayIfNeeded()
    let switches: [String]
    let popup: String
    switch tab {
    case .general:
        switches = [L10n.text("Launch at login", comment: ""),
                    L10n.text("Check for updates automatically", comment: "")]
        popup = L10n.text("Panel position", comment: "")
    case .privacy:
        switches = [L10n.text("Hide Clipnoir windows from screen capture", comment: ""),
                    L10n.text("Keep copies from password managers", comment: ""),
                    L10n.text("Detect secrets automatically", comment: ""),
                    L10n.text("Require login password to paste secrets", comment: "")]
        popup = L10n.text("Delete unpinned secrets after", comment: "")
    case .history:
        switches = []
        popup = L10n.text("Keep up to", comment: "")
    }
    func controls(in element: Any, roles: Set<String>) -> [NSCell] {
        let role = appKitAttribute(.role, of: element) as? String ?? ""
        let children = appKitAttribute(.children, of: element) as? [Any] ?? []
        let cell = roles.contains(role) ? element as? NSCell : nil
        return (cell.map { [$0] } ?? []) + children.flatMap { controls(in: $0, roles: roles) }
    }
    func name(of cell: NSCell) -> String {
        appKitAttribute(.description, of: cell) as? String ?? ""
    }
    let switchCells = controls(in: host, roles: ["AXCheckBox", "AXSwitch"])
    #expect(Set(switchCells.map { name(of: $0) }) == Set(switches))
    for cell in switchCells {
        let button = try #require(cell.controlView as? NSButton)
        #expect(button.bounds.size == NSSize(width: 36, height: 16))
    }
    let popupCells = controls(in: host, roles: ["AXPopUpButton", "AXMenuButton"])
    #expect(popupCells.map { name(of: $0) } == [popup])

    if tab == .general {
        let updateName = L10n.text("Check for updates automatically", comment: "")
        let cell = try #require(switchCells.first { name(of: $0) == updateName } as? NSButtonCell)
        #expect(appKitAttribute(.subrole, of: cell) as? String == NSAccessibility.Subrole.switch.rawValue)
        #expect((appKitAttribute(.value, of: cell) as? NSNumber)?.boolValue == false)
        #expect(cell.accessibilityPerformPress())
        #expect(session.preferences.checkForUpdates)
        #expect((appKitAttribute(.value, of: cell) as? NSNumber)?.boolValue == true)
    }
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
