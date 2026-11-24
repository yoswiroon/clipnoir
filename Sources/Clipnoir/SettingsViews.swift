import AppKit
import Carbon
import ClipnoirCore
import SwiftUI

@MainActor
struct SettingsPalette: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    private var highContrast: Bool { DisplayAccessibility.shared.increaseContrast }
    var paper: Color { ClipnoirPalette.paper.color(in: scheme) }
    var base: Color { ClipnoirPalette.base.color(in: scheme) }
    var ink: Color { ClipnoirPalette.ink.color(in: scheme) }
    var muted: Color { highContrast ? ink : ClipnoirPalette.muted.color(in: scheme) }
    var line: Color { ClipnoirPalette.line.color(in: scheme) }
    var border: Color { highContrast ? ink : line }
    var switchOff: Color { ClipnoirPalette.switchOff.color(in: scheme) }
}

private enum SettingsForm {
    static let inset: CGFloat = 12
    static let minimumRowHeight: CGFloat = 36
}

struct SettingsBody: View {
    @Bindable var session: SettingsSession
    @State private var detectsExpanded = false
    @State private var selectedApp: String?
    private var palette = SettingsPalette()
    private var noteLineSpacing: CGFloat { L10n.current.language == .thai ? 12 : 8 }

    init(session: SettingsSession) { self.session = session }

    var body: some View {
        ScrollView {
            form
                .id(session.tab)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [tab = session.tab] height in
                    session.onBodyHeight?(tab, height)
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 592)
        .frame(maxHeight: session.bodyLimit)
        .background(palette.base)
        .foregroundStyle(palette.ink)
        .disabled(session.showingSheet)
        .overlay { if session.showingSheet { Color.black.opacity(0.12).allowsHitTesting(false) } }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: 16) {
            switch session.tab {
            case .general: general
            case .privacy: privacy
            case .history: history
            }
        }
        .padding(.top, 16)
        .padding([.horizontal, .bottom], 24)
        .frame(width: 592)
        .font(.system(size: 13))
    }

    private var general: some View {
        let _ = session.shortcuts.layoutRevision
        @Bindable var preferences = session.preferences
        return Group {
            section(L10n.text("Shortcuts", comment: "General keyboard shortcuts section")) {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    shortcutRow(action)
                    if action != .ignoreNext { rule }
                }
                note(L10n.text("Click a shortcut to change it. Press Esc to cancel.", comment: "Shortcut recorder instructions"))
            }
            section(L10n.text("Behavior", comment: "General behavior section")) {
                switchRow(L10n.text("Launch at login", comment: "Launch at login toggle"),
                          isOn: Binding(get: { session.loginStatus == .enabled }, set: { session.setLogin($0) }))
                if session.loginStatus == .requiresApproval {
                    note(LoginItem.approvalNote)
                }
                if let notice = session.notice { note(notice) }
                rule
                popupRow(L10n.text("Panel position", comment: "Clipboard panel placement setting"),
                         selection: $preferences.panelPosition, choices: PanelPosition.allCases, label: \.title)
                rule
                row(L10n.text("Auto-paste", comment: "Accessibility status row heading")) {
                    if session.trusted {
                        Text(L10n.text("Accessibility granted", comment: "Auto-paste is available"))
                            .font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                    } else {
                        Button(L10n.text("Open System Settings", comment: "Open the Accessibility privacy pane"), action: session.openAccessibility)
                    }
                }
                if !session.trusted {
                    note(L10n.text("Accessibility is not granted. Return or a click copies only.", comment: "Auto-paste permission and copy-only fallback"))
                }
            }
            section(L10n.text("Updates", comment: "Software update checks section")) {
                switchRow(L10n.text("Check for updates automatically", comment: "Opt in to automatic update checks"),
                          isOn: $preferences.checkForUpdates)
                note(L10n.text("Clipnoir connects only to check for updates and to download updates you choose.", comment: "Update network use and download consent"))
                if case .failed = session.updates.state {
                    note(L10n.text("Couldn’t check for updates.", comment: "Muted update check failure"))
                }
                rule
                row(L10n.text("Version", comment: "Installed app version row")) {
                    Text(session.version.display).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                    if case .available(let release) = session.updates.state {
                        let title = L10n.text("Update to \(release.version)…", comment: "Open the update alert for this version")
                        Button(title) { session.showUpdate(release) }
                            .accessibilityLabel(title)
                    }
                }
            }
        }
    }

    private var privacy: some View {
        let _ = session.shortcuts.layoutRevision
        @Bindable var preferences = session.preferences
        return Group {
            section(L10n.text("Screen sharing", comment: "Screen sharing privacy section")) {
                switchRow(L10n.text("Hide Clipnoir windows from screen capture", comment: "Toggle window capture exclusion"),
                          isOn: $preferences.hideFromCapture)
                if !preferences.hideFromCapture {
                    warning(L10n.text("Clipnoir windows may appear in screenshots and screen shares.", comment: "Capture exclusion is disabled"))
                        .padding(.horizontal, SettingsForm.inset).padding(.bottom, 8)
                }
                rule
                row(ShortcutAction.shareMode.title) {
                    let unavailable = session.shortcuts.unavailableLabel(for: .shareMode)
                    let shortcut = session.shortcuts.saved(.shareMode)?.display ?? Self.notSet
                    HStack(spacing: 8) {
                        Text(shortcut).accessibilityLabel(unavailable ?? shortcut)
                        if unavailable != nil { SettingsWarningIcon().accessibilityHidden(true) }
                    }
                    .frame(minHeight: 24)
                }
                note(L10n.text("Hides content in history and previews.\nLabels and times stay visible. Press ⌘Y to peek at one item.", comment: "Explanation and limitations of share mode"))
                rule.padding(.horizontal, SettingsForm.inset).padding(.top, 8)
                note(L10n.text("Capture hiding does not cover mirrored displays, AirPlay or projectors. Use share mode there.", comment: "Display mirroring is not protected by window capture exclusion"))
                    .padding(.top, 8)
                note(L10n.text("Protection may change after a macOS update.", comment: "Capture exclusion depends on macOS behavior"), size: 11)
            }
            section(L10n.text("Secrets", comment: "Secret capture and retention section")) {
                switchRow(L10n.text("Keep copies from password managers", comment: "Record concealed and always-secret app copies"),
                          isOn: $preferences.recordConcealed)
                if !preferences.recordConcealed {
                    note(L10n.text("Copies marked by password managers and copies from always-secret apps are not recorded.", comment: "Concealed and always-secret app items are skipped when disabled"))
                }
                rule
                switchRow(L10n.text("Detect secrets automatically", comment: "Enable secret detection by text patterns"),
                          isOn: $preferences.detectSecretPatterns)
                detectionDisclosure
                rule
                appList
                rule
                let expiry = preferences.secretExpirySeconds
                var expiryChoices: [Int] {
                    let choices = SettingsDefaults.expiryChoices
                    return choices.contains(expiry) ? choices : choices + [expiry]
                }
                popupRow(L10n.text("Delete unpinned secrets after", comment: "How long to retain unpinned secrets"),
                         selection: $preferences.secretExpirySeconds, choices: expiryChoices, label: Self.expiryTitle)
                if preferences.secretExpirySeconds == 0 {
                    note(L10n.text("Secrets stay until you delete them.", comment: "Never expire secrets setting"))
                }
                note(L10n.text("Pinned secrets do not expire.", comment: "Pins are not subject to expiry"))
                rule
                switchRow(session.hasTouchID
                          ? L10n.text("Require Touch ID to paste secrets", comment: "Secret paste authentication on Macs with Touch ID")
                          : L10n.text("Require login password to paste secrets", comment: "Secret paste authentication without Touch ID"),
                          isOn: $preferences.requireAuthToPasteSecrets)
            }
        }
    }

    private var history: some View {
        Group {
            section(L10n.text("History", comment: "History retention section")) {
                let title = L10n.text("Keep up to", comment: "Unpinned item count limit")
                popupRow(title, selection: Binding(get: { session.preferences.maxUnpinnedItems }, set: { count in
                    Task { await session.changeLimit(count) }
                }), choices: SettingsDefaults.itemLimits) { count in
                    L10n.text("\(count) items", comment: "History item limit choice")
                }
                .disabled(!session.historyReady || session.editingHistory)
                note(L10n.text("Pins do not count toward the item limit. Total storage is limited to 1 GB.", comment: "History count and byte limits"))
            }
            section(L10n.text("Storage", comment: "History disk usage section")) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(L10n.text("Storage used", comment: "History disk usage label")).frame(minHeight: 24)
                    Text(storageDescription).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                    Button(L10n.text("Show in Finder", comment: "Reveal history folder in Finder"), action: session.showInFinder)
                        .padding(.top, 8)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, SettingsForm.inset)
            }
            section(L10n.text("Manage data", comment: "History operations and diagnostics section")) {
                row(L10n.text("Clear history", comment: "Clear unpinned history row")) {
                    Button(L10n.text("Clear History…", comment: "Show the clear history confirmation")) {
                        Task { await session.confirmHistoryChange(delete: false) }
                    }
                    .disabled(!session.canClear || session.editingHistory)
                }
                note(L10n.text("Removes unpinned items. Keeps your pins.", comment: "Explain clearing unpinned history"))
                rule
                row(L10n.text("Diagnostics", comment: "Diagnostics row name")) {
                    Button(L10n.text("Copy Diagnostics", comment: "Copy content-free diagnostics")) {
                        Task { await session.copyDiagnostics() }
                    }
                }
                note(L10n.text("Includes versions, settings, counts and timings. Never includes clipboard content.", comment: "Content-free diagnostic report description"))
                rule
                row(L10n.text("Delete everything", comment: "Delete all history row")) {
                    SettingsDestructiveButton(title: L10n.text("Delete Everything…", comment: "Show irreversible history deletion confirmation")) {
                        Task { await session.confirmHistoryChange(delete: true) }
                    }
                    .disabled(!session.historyReady || session.editingHistory)
                }
                note(L10n.text("Includes pins and the encryption key.", comment: "Scope of deleting everything"))
            }
            if let notice = session.notice {
                Text(notice).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
            }
        }
    }

    private var storageDescription: String {
        guard let storage = session.storage else {
            return L10n.text("Storage information unavailable", comment: "No disk usage stats are available")
        }
        let size = L10n.current.byteCount(Int64(storage.bytes), style: .decimal)
        return L10n.text("\(size) of 1 GB · \(storage.items) items · \(storage.pinned) pinned", comment: "History storage usage, item count and pinned count")
    }

    private var detectionDisclosure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(DisplayAccessibility.shared.reduceMotion ? nil : .easeOut(duration: 0.15)) { detectsExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(detectsExpanded ? 90 : 0))
                        .frame(width: 16).accessibilityHidden(true)
                    Text(L10n.text("What is detected?", comment: "Disclosure of secret detection rules"))
                }
                .frame(minHeight: 24)
            }
            .buttonStyle(.plain)
            .accessibilityValue(detectsExpanded
                ? L10n.text("Expanded", comment: "VoiceOver value for an open disclosure")
                : L10n.text("Collapsed", comment: "VoiceOver value for a closed disclosure"))
            if detectsExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    noteText(L10n.text("API keys and tokens for OpenAI, Anthropic, GitHub and AWS; JWTs and PEM private keys.", comment: "Supported token and key patterns"))
                    noteText(L10n.text("Database URLs containing passwords, and .env entries containing keys or passwords.", comment: "Database and environment secret patterns"))
                    if session.preferences.recordConcealed {
                        noteText(L10n.text("Pattern detection checks text, not images or files. Concealed copies from password managers and copies from the apps below are also kept secret.", comment: "Pattern detection is text-only; explicit signals are independent"))
                    } else {
                        noteText(L10n.text("Pattern detection checks text, not images or files.", comment: "Scope of automatic secret pattern detection"))
                    }
                }
            }
        }
        .font(.system(size: 12)).foregroundStyle(palette.muted)
        .padding(.horizontal, SettingsForm.inset).padding(.bottom, 8)
    }

    private var appList: some View {
        let apps = session.preferences.alwaysSecretApps.sorted().map(SecretAppRow.init)
        return VStack(alignment: .leading, spacing: 4) {
            Text(L10n.text("Always-secret apps", comment: "Configured app list heading"))
                .font(.system(size: 12)).frame(minHeight: 24)
            VStack(spacing: 0) {
                if apps.isEmpty {
                    noteText(L10n.text("No apps added.\nUse + to choose an app.", comment: "Empty always-secret app list"))
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(8)
                } else {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(apps) { app in
                                Button { selectedApp = app.id } label: {
                                    HStack(spacing: 8) {
                                        if let icon = app.icon { Image(nsImage: icon).resizable().frame(width: 16, height: 16).accessibilityHidden(true) }
                                        else { Image(systemName: "app").frame(width: 16, height: 16).accessibilityHidden(true) }
                                        Text(app.name).lineLimit(1).frame(minHeight: 28)
                                    }
                                    .padding(.horizontal, 8)
                                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                                    .background(selectedApp == app.id ? palette.line : .clear)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(selectedApp == app.id ? .isSelected : [])
                                if app.id != apps.last?.id { rule }
                            }
                        }
                    }
                    .frame(height: min(164, CGFloat(apps.count * 33 - 1)))
                    .scrollBounceBehavior(.basedOnSize)
                }
                rule
                HStack(spacing: 0) {
                    appTool("plus", name: L10n.text("Add an Always-Secret App", comment: "App picker button accessibility label")) {
                        Task { if let app = await session.selectApp() { selectedApp = app } }
                    }
                    Rectangle().fill(palette.line).frame(width: 1, height: 28)
                    appTool("minus", name: L10n.text("Remove Selected App", comment: "Always-secret app remove button accessibility label")) {
                        if let selectedApp { session.preferences.alwaysSecretApps.remove(selectedApp) }
                        selectedApp = nil
                    }
                    .disabled(selectedApp == nil)
                    Rectangle().fill(palette.line).frame(width: 1, height: 28)
                    Spacer(minLength: 0)
                }
            }
            .background(palette.base)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border, lineWidth: 1).allowsHitTesting(false) }
        }
        .padding(.horizontal, SettingsForm.inset)
        .padding(.vertical, 8)
    }

    private func appTool(_ symbol: String, name: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 13)).frame(width: 32, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .foregroundStyle(palette.muted)
        .accessibilityLabel(name)
    }

    private func shortcutRow(_ action: ShortcutAction) -> some View {
        let shortcuts = session.shortcuts
        let recording = shortcuts.recording == action
        let value = shortcuts.active[action] ?? shortcuts.saved(action)
        let conflict = recording ? nil : shortcuts.warning(for: action)
        return HStack(alignment: .top, spacing: 16) {
            Text(action.title)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    ZStack(alignment: .trailing) {
                        Group {
                            if recording {
                                Text(L10n.text("Type a shortcut…", comment: "Shortcut recording prompt"))
                                    .font(.system(size: 12)).foregroundStyle(palette.muted)
                            } else if let value {
                                SettingsKeycaps(keys: value.keycaps, compact: true).accessibilityHidden(true)
                            } else {
                                Text(Self.notSet).font(.system(size: 12)).foregroundStyle(palette.muted)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        if conflict != nil { SettingsWarningIcon().padding(.trailing, 8).accessibilityHidden(true) }
                    }
                    .frame(width: 192, height: 24)
                    .background(recording ? palette.paper : palette.base, in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6).strokeBorder(conflict == nil ? palette.border : palette.ink, lineWidth: 1)
                    }
                    .overlay {
                        if recording {
                            RoundedRectangle(cornerRadius: 8).strokeBorder(Color.accentColor.opacity(0.30), lineWidth: 3)
                                .padding(-4).allowsHitTesting(false)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                    SettingsShortcutRecorder(shortcuts: shortcuts, shortcut: action, recording: recording)
                        .frame(width: 192, height: 32)
                }
                if let conflict { warning(conflict) }
            }
            .frame(width: 192)
        }
        .padding(.horizontal, SettingsForm.inset)
        .padding(.vertical, 2)
        .frame(minHeight: SettingsForm.minimumRowHeight)
    }

    private static var notSet: String { L10n.text("Not set", comment: "Shortcut not configured") }
    private static func expiryTitle(_ seconds: Int) -> String {
        switch seconds {
        case 0: L10n.text("Never", comment: "Do not automatically delete secrets")
        case 3_600: L10n.text("1 hour", comment: "Secret expiry option")
        case 28_800: L10n.text("8 hours", comment: "Secret expiry option")
        case 86_400: L10n.text("24 hours", comment: "Secret expiry option")
        case 604_800: L10n.text("7 days", comment: "Secret expiry option")
        default: L10n.text("\(seconds) seconds", comment: "Custom secret expiry option already stored in preferences")
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).fontWeight(.semibold).frame(minHeight: 24).padding(.leading, 8).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0, content: rows)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(palette.paper, in: RoundedRectangle(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(palette.border, lineWidth: 1).allowsHitTesting(false) }
        }
    }

    private func row(_ title: String, hideAccessibilityTitle: Bool = false, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 16) {
            Text(title).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(hideAccessibilityTitle)
            control()
        }
        .padding(.horizontal, SettingsForm.inset)
        .padding(.vertical, 4)
        .frame(minHeight: SettingsForm.minimumRowHeight)
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        SettingsSwitchRow(title: title, isOn: isOn)
    }

    private func popupRow<Value: Equatable>(_ title: String, selection: Binding<Value>, choices: [Value],
                                           label: @escaping (Value) -> String) -> some View {
        row(title, hideAccessibilityTitle: true) {
            SettingsPopup(title: title, selection: selection, choices: choices, label: label)
                .fixedSize(horizontal: true, vertical: false)
                .frame(maxWidth: 192, minHeight: 28, alignment: .trailing)
        }
    }

    private func note(_ text: String, size: CGFloat = 12) -> some View {
        noteText(text, size: size).padding(.horizontal, SettingsForm.inset).padding(.bottom, 8)
    }
    private func noteText(_ text: String, size: CGFloat = 12) -> some View {
        Text(text).font(.system(size: size)).foregroundStyle(palette.muted).lineSpacing(noteLineSpacing)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 24, alignment: .leading)
    }
    private func warning(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            SettingsWarningIcon()
                .accessibilityHidden(true)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            Text(text).font(.system(size: 12)).lineSpacing(noteLineSpacing)
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 24, alignment: .leading)
        }
        .foregroundStyle(palette.ink)
    }
    private var rule: some View { Rectangle().fill(palette.line).frame(height: 1).accessibilityHidden(true) }
}

private struct SettingsShortcutRecorder: NSViewRepresentable {
    let shortcuts: ShortcutSettings
    let shortcut: ShortcutAction
    let recording: Bool
    @Environment(\.isEnabled) private var enabled

    func makeNSView(context: Context) -> ShortcutRecorderButton {
        ShortcutRecorderButton(shortcuts: shortcuts, shortcut: shortcut)
    }

    func updateNSView(_ button: ShortcutRecorderButton, context: Context) {
        button.isEnabled = enabled
        button.focusRingType = recording ? .none : .exterior
    }
}

private struct SettingsPopup<Value: Equatable>: NSViewRepresentable {
    let title: String
    @Binding var selection: Value
    let choices: [Value]
    let label: (Value) -> String
    @Environment(\.isEnabled) private var enabled

    func makeCoordinator() -> SettingsPopupAction { SettingsPopupAction() }

    func makeNSView(context: Context) -> NSPopUpButton {
        let button = SettingsPopupButton(frame: .zero, pullsDown: false)
        button.autoenablesItems = false
        button.target = context.coordinator
        button.action = #selector(SettingsPopupAction.select(_:))
        return button
    }

    func updateNSView(_ button: NSPopUpButton, context: Context) {
        let titles = choices.map(label)
        if button.itemTitles != titles {
            button.removeAllItems()
            button.addItems(withTitles: titles)
        }
        button.selectItem(at: choices.firstIndex(of: selection) ?? -1)
        button.isEnabled = enabled
        button.setAccessibilityLabel(title)
        // AppKit exposes the pop-up's cell as the accessible control.
        button.cell?.setAccessibilityLabel(title)
        context.coordinator.onSelect = { index in
            if choices.indices.contains(index) { selection = choices[index] }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSPopUpButton, context: Context) -> CGSize? {
        let size = nsView.intrinsicContentSize
        return CGSize(width: min(192, size.width), height: size.height)
    }
}

@MainActor
private final class SettingsPopupAction: NSObject {
    var onSelect: ((Int) -> Void)?

    @objc func select(_ sender: NSPopUpButton) { onSelect?(sender.indexOfSelectedItem) }
}

@MainActor
private final class SettingsPopupButton: NSPopUpButton {
    override class var cellClass: AnyClass? {
        get { SettingsPopupCell.self }
        set {}
    }
}

@MainActor
private final class SettingsPopupCell: NSPopUpButtonCell {
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .description { return MainActor.assumeIsolated { accessibilityLabel() } }
        return super.accessibilityAttributeValue(attribute)
    }
}

@MainActor
final class ShortcutRecorderButton: NSButton {
    private let shortcuts: ShortcutSettings
    private let shortcut: ShortcutAction

    override class var cellClass: AnyClass? {
        get { ShortcutRecorderCell.self }
        set {}
    }

    init(shortcuts: ShortcutSettings, shortcut: ShortcutAction) {
        self.shortcuts = shortcuts
        self.shortcut = shortcut
        super.init(frame: .zero)
        title = ""
        isBordered = false
        focusRingType = .exterior
        target = self
        action = #selector(startRecording)
        setAccessibilityLabel(L10n.text("\(shortcut.title) shortcut", comment: "VoiceOver label for a shortcut recorder"))
    }

    required init?(coder: NSCoder) { nil }
    override var acceptsFirstResponder: Bool { isEnabled }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 6, yRadius: 6).fill()
    }

    override func accessibilityValue() -> Any? {
        if shortcuts.recording == shortcut { return ShortcutSettings.recordingPrompt }
        let binding = shortcuts.active[shortcut] ?? shortcuts.saved(shortcut)
        return binding?.display ?? L10n.text("None", comment: "VoiceOver value for an unset shortcut")
    }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        startRecording()
        return true
    }

    override func keyDown(with event: NSEvent) {
        if ShortcutModifiers(event.modifierFlags).isEmpty,
           [kVK_Space, kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)) {
            if !event.isARepeat { startRecording() }
            return
        }
        super.keyDown(with: event)
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        if shortcuts.recording == shortcut { shortcuts.cancelRecording() }
        return true
    }

    @objc private func startRecording() {
        guard isEnabled else { return }
        if let window, window.firstResponder !== self { window.makeFirstResponder(self) }
        shortcuts.beginRecording(shortcut)
    }
}

@MainActor
private final class ShortcutRecorderCell: NSButtonCell {
    // A standalone NSButton exposes its cell to AppKit's AX client. Forward the
    // recorder's label and live value through that cell's attribute interface.
    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .description || attribute == .value {
            return MainActor.assumeIsolated { () -> String? in
                guard let button = controlView as? ShortcutRecorderButton else { return nil }
                return attribute == .description ? button.accessibilityLabel() : button.accessibilityValue() as? String
            }
        }
        return super.accessibilityAttributeValue(attribute)
    }
}

struct SettingsKeycaps: View {
    let keys: [String]
    let compact: Bool
    private var palette = SettingsPalette()

    init(keys: [String], compact: Bool = false) {
        self.keys = keys
        self.compact = compact
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                Text(key).font(.system(size: compact ? 11 : 13))
                    .padding(.horizontal, compact ? 3 : 4)
                    .frame(minWidth: compact ? 16 : 20, minHeight: compact ? 18 : 24)
                    .background(palette.paper, in: RoundedRectangle(cornerRadius: 4))
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(keys.joined())
        .accessibilityAddTraits(.isStaticText)
    }
}

struct SettingsWarningIcon: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle").font(.system(size: 13))
            .frame(width: 16, height: 24)
    }
}

private struct SettingsSwitchRow: View {
    let title: String
    @Binding var isOn: Bool
    private var palette = SettingsPalette()

    init(title: String, isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        HStack(spacing: 16) {
            Text(title).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .contentShape(Rectangle())
                .onTapGesture { isOn.toggle() }
                .accessibilityHidden(true)
            Capsule()
                .fill(isOn ? Color.accentColor : palette.switchOff)
                .overlay { Capsule().strokeBorder(isOn ? Color.accentColor : palette.border, lineWidth: 1) }
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle().fill(.white).frame(width: 12, height: 12).shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                        .padding(.horizontal, 2)
                }
                .frame(width: 36, height: 16)
                .accessibilityHidden(true)
                .animation(DisplayAccessibility.shared.reduceMotion ? nil : .easeOut(duration: 0.15), value: isOn)
                .overlay { SettingsSwitchInput(title: title, isOn: $isOn) }
        }
        .padding(.horizontal, SettingsForm.inset)
        .padding(.vertical, 4)
        .frame(minHeight: SettingsForm.minimumRowHeight)
    }
}

private struct SettingsSwitchInput: NSViewRepresentable {
    let title: String
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var enabled

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> SettingsSwitchButton {
        let button = SettingsSwitchButton(frame: .zero)
        button.setButtonType(.switch)
        button.title = ""
        button.focusRingType = .exterior
        button.target = context.coordinator
        button.action = #selector(Coordinator.change(_:))
        return button
    }

    func updateNSView(_ button: SettingsSwitchButton, context: Context) {
        button.state = isOn ? .on : .off
        button.isEnabled = enabled
        button.setAccessibilityLabel(title)
        button.cell?.setAccessibilityLabel(title)
        context.coordinator.onChange = { isOn = $0 }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: SettingsSwitchButton, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }

    @MainActor final class Coordinator: NSObject {
        var onChange: ((Bool) -> Void)?
        @objc func change(_ sender: NSButton) { onChange?(sender.state == .on) }
    }
}

@MainActor
private final class SettingsSwitchButton: NSButton {
    override class var cellClass: AnyClass? {
        get { SettingsSwitchCell.self }
        set {}
    }

    // SwiftUI draws the row and pill underneath this native input control.
    override var isOpaque: Bool { false }
    override func draw(_ dirtyRect: NSRect) {}
    override var acceptsFirstResponder: Bool { isEnabled }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { NSBezierPath(roundedRect: bounds, xRadius: 8, yRadius: 8).fill() }

    override func accessibilityPerformPress() -> Bool {
        guard isEnabled else { return false }
        performClick(nil)
        return true
    }
}

@MainActor
private final class SettingsSwitchCell: NSButtonCell {
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .switch }

    override func accessibilityPerformPress() -> Bool {
        (controlView as? SettingsSwitchButton)?.accessibilityPerformPress() ?? false
    }

    @available(macOS, deprecated: 10.10)
    override func accessibilityAttributeValue(_ attribute: NSAccessibility.Attribute) -> Any? {
        if attribute == .description { return MainActor.assumeIsolated { accessibilityLabel() } }
        if attribute == .subrole { return NSAccessibility.Subrole.switch.rawValue }
        return super.accessibilityAttributeValue(attribute)
    }

    override func hitTest(for event: NSEvent, in cellFrame: NSRect, of controlView: NSView) -> NSCell.HitResult {
        if cellFrame.contains(controlView.convert(event.locationInWindow, from: nil)) {
            return [.contentArea, .trackableArea]
        }
        return super.hitTest(for: event, in: cellFrame, of: controlView)
    }
}

private struct SettingsDestructiveButton: NSViewRepresentable {
    let title: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }
    func makeNSView(context: Context) -> NSButton {
        let button = NSButton(title: title, target: context.coordinator, action: #selector(Coordinator.click))
        button.bezelStyle = .rounded
        button.hasDestructiveAction = true
        return button
    }
    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        button.attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: enabled ? NSColor.systemRed : .disabledControlTextColor])
        button.isEnabled = enabled
    }
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? { nsView.intrinsicContentSize }

    @MainActor final class Coordinator {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func click() { action() }
    }
}
@MainActor
private struct SecretAppRow: Identifiable {
    let id: String
    let name: String
    let icon: NSImage?
    init(_ id: String) {
        self.id = id
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
        let bundle = url.flatMap(Bundle.init(url:))
        let fallback = switch id {
        case "com.apple.Passwords": L10n.text("Passwords", comment: "Default always-secret app when unavailable")
        case "com.apple.keychainaccess": L10n.text("Keychain Access", comment: "Default always-secret app when unavailable")
        default: L10n.text("Unavailable app", comment: "An always-secret app could not be found")
        }
        name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url?.deletingPathExtension().lastPathComponent
            ?? fallback
        icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}
