import AppKit
import ClipnoirCore
import SwiftUI

struct SettingsPalette: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    private func color(_ light: UInt32, _ dark: UInt32) -> Color {
        let hex = scheme == .dark ? dark : light
        return Color(red: Double(hex >> 16) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
    var paper: Color { color(0xFFFFFF, 0x1C1E22) }
    var base: Color { color(0xF3F5F8, 0x30363E) }
    var ink: Color { color(0x1C1E22, 0xF3F5F8) }
    var muted: Color { contrast == .increased ? ink : color(0x454E59, 0xD5DCE5) }
    var line: Color { color(0xD5DCE5, 0x5F6B78) }
    var border: Color { contrast == .increased ? ink : line }
    var switchOff: Color { color(0x7C8794, 0x7C8794) }
}

struct SettingsBody: View {
    @Bindable var session: SettingsSession
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detectsExpanded = false
    @State private var selectedApp: String?
    private var palette = SettingsPalette()

    init(session: SettingsSession) { self.session = session }

    var body: some View {
        ScrollView {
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
            .id(session.tab)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { [tab = session.tab] height in
                session.onBodyHeight?(tab, height)
            }
        }
        .coordinateSpace(name: "SettingsBody")
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: 592)
        .frame(maxHeight: session.bodyLimit)
        .background(palette.base)
        .foregroundStyle(palette.ink)
        .font(.system(size: 13))
        .disabled(session.showingSheet)
        .overlay { if session.showingSheet { Color.black.opacity(0.12).allowsHitTesting(false) } }
    }

    private var general: some View {
        let _ = session.layoutRevision
        @Bindable var preferences = session.preferences
        return Group {
            section(String(localized: "Shortcuts", comment: "General keyboard shortcuts section")) {
                ForEach(ShortcutAction.allCases, id: \.self) { action in
                    shortcutRow(action)
                    if action != .ignoreNext { rule }
                }
                note(String(localized: "Click a shortcut to change it. Press Esc to cancel.", comment: "Shortcut recorder instructions"))
            }
            section(String(localized: "Behavior", comment: "General behavior section")) {
                switchRow(String(localized: "Launch at login", comment: "Launch at login toggle"),
                          isOn: Binding(get: { session.loginStatus == .enabled }, set: { session.setLogin($0) }))
                if session.loginStatus == .requiresApproval {
                    note(LoginItem.approvalNote)
                }
                if let notice = session.notice { note(notice) }
                rule
                row(String(localized: "Panel position", comment: "Clipboard panel placement setting")) {
                    Picker(String(localized: "Panel position", comment: "Clipboard panel placement setting"), selection: $preferences.panelPosition) {
                        ForEach(PanelPosition.allCases, id: \.self) { position in Text(position.title).tag(position) }
                    }
                    .settingsPopup()
                }
                rule
                row(String(localized: "Auto-paste", comment: "Accessibility status row heading")) {
                    if session.trusted {
                        Text(String(localized: "Accessibility granted", comment: "Auto-paste is available"))
                            .font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                    } else {
                        Button(String(localized: "Open System Settings", comment: "Open the Accessibility privacy pane"), action: session.openAccessibility)
                    }
                }
                if !session.trusted {
                    note(String(localized: "Accessibility is not granted. Return or a click copies only.", comment: "Auto-paste permission and copy-only fallback"))
                }
            }
            section(String(localized: "Updates", comment: "Software update checks section")) {
                switchRow(String(localized: "Check for updates automatically", comment: "Opt in to automatic update checks"),
                          isOn: $preferences.checkForUpdates)
                note(String(localized: "Checking for updates is Clipnoir’s only network use.", comment: "Update check privacy note"))
                switch session.updates.state {
                case .idle: EmptyView()
                case .failed:
                    note(String(localized: "Couldn’t check for updates.", comment: "Muted update check failure"))
                case .available(let version, let url):
                    Link(String(localized: "Version \(version) is available", comment: "New version link to release notes"), destination: url)
                        .font(.system(size: 12)).frame(minHeight: 24).padding(.horizontal, 16).padding(.bottom, 8)
                }
                rule
                row(String(localized: "Version", comment: "Installed app version row")) {
                    Text(session.version.display).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                }
            }
        }
    }

    private var privacy: some View {
        let _ = session.layoutRevision
        @Bindable var preferences = session.preferences
        return Group {
            section(String(localized: "Screen sharing", comment: "Screen sharing privacy section")) {
                switchRow(String(localized: "Hide Clipnoir windows from screen capture", comment: "Toggle window capture exclusion"),
                          isOn: $preferences.hideFromCapture)
                if !preferences.hideFromCapture {
                    warning(String(localized: "Clipnoir windows may appear in screenshots and screen shares.", comment: "Capture exclusion is disabled"))
                        .padding(.horizontal, 16).padding(.bottom, 8)
                }
                rule
                row(ShortcutAction.shareMode.title) {
                    let unavailable = session.shortcuts.unavailableLabel(for: .shareMode)
                    HStack(spacing: 8) {
                        Text(session.shortcuts.saved(.shareMode)?.display ?? Self.notSet)
                            .accessibilityHidden(unavailable != nil)
                        if let unavailable { SettingsWarningIcon().accessibilityLabel(unavailable) }
                    }
                    .frame(minHeight: 24)
                }
                note(String(localized: "Hides content in history and previews.\nLabels and times stay visible. Press ⌘Y to peek at one item.", comment: "Explanation and limitations of share mode"))
                rule.padding(.horizontal, 16).padding(.top, 8)
                note(String(localized: "Capture hiding does not cover mirrored displays, AirPlay or projectors. Use share mode there.", comment: "Display mirroring is not protected by window capture exclusion"))
                    .padding(.top, 8)
                note(String(localized: "Protection may change after a macOS update.", comment: "Capture exclusion depends on macOS behavior"), size: 11)
            }
            section(String(localized: "Secrets", comment: "Secret capture and retention section")) {
                switchRow(String(localized: "Keep copies from password managers", comment: "Record concealed and always-secret app copies"),
                          isOn: $preferences.recordConcealed)
                if !preferences.recordConcealed {
                    note(String(localized: "Copies marked by password managers and copies from always-secret apps are not recorded.", comment: "Concealed and always-secret app items are skipped when disabled"))
                }
                rule
                switchRow(String(localized: "Detect secrets automatically", comment: "Enable secret detection by text patterns"),
                          isOn: $preferences.detectSecretPatterns)
                detectionDisclosure
                rule
                appList
                rule
                row(String(localized: "Delete unpinned secrets after", comment: "How long to retain unpinned secrets")) {
                    Picker(String(localized: "Delete unpinned secrets after", comment: "How long to retain unpinned secrets"),
                           selection: $preferences.secretExpirySeconds) {
                        ForEach(SettingsDefaults.expiryChoices, id: \.self) { seconds in Text(Self.expiryTitle(seconds)).tag(seconds) }
                        if !SettingsDefaults.expiryChoices.contains(preferences.secretExpirySeconds) {
                            Text(Self.expiryTitle(preferences.secretExpirySeconds)).tag(preferences.secretExpirySeconds)
                        }
                    }
                    .settingsPopup()
                }
                if preferences.secretExpirySeconds == 0 {
                    note(String(localized: "Secrets stay until you delete them.", comment: "Never expire secrets setting"))
                }
                note(String(localized: "Pinned secrets do not expire.", comment: "Pins are not subject to expiry"))
                rule
                switchRow(session.hasTouchID
                          ? String(localized: "Require Touch ID to paste secrets", comment: "Secret paste authentication on Macs with Touch ID")
                          : String(localized: "Require login password to paste secrets", comment: "Secret paste authentication without Touch ID"),
                          isOn: $preferences.requireAuthToPasteSecrets)
            }
        }
    }

    private var history: some View {
        Group {
            section(String(localized: "History", comment: "History retention section")) {
                let title = String(localized: "Keep up to", comment: "Unpinned item count limit")
                row(title) {
                    Picker(title, selection: Binding(get: { session.preferences.maxUnpinnedItems }, set: { count in
                        Task { await session.changeLimit(count) }
                    })) {
                        ForEach(SettingsDefaults.itemLimits, id: \.self) { count in
                            Text(String(localized: "\(count) items", comment: "History item limit choice")).tag(count)
                        }
                    }
                    .settingsPopup()
                    .disabled(!session.historyReady || session.editingHistory)
                }
                note(String(localized: "Pins do not count toward the item limit. Total storage is limited to 1 GB.", comment: "History count and byte limits"))
            }
            section(String(localized: "Storage", comment: "History disk usage section")) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(String(localized: "Storage used", comment: "History disk usage label")).frame(minHeight: 24)
                    Text(storageDescription).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
                    Button(String(localized: "Show in Finder", comment: "Reveal history folder in Finder"), action: session.showInFinder)
                        .padding(.top, 8)
                }
                .padding(.vertical, 8)
                .padding(.horizontal, 16)
            }
            section(String(localized: "Manage data", comment: "History operations and diagnostics section")) {
                row(String(localized: "Clear history", comment: "Clear unpinned history row")) {
                    Button(String(localized: "Clear history…", comment: "Show the clear history confirmation")) {
                        Task { await session.confirmHistoryChange(delete: false) }
                    }
                    .disabled(!session.canClear || session.editingHistory)
                }
                note(String(localized: "Removes unpinned items. Keeps your pins.", comment: "Explain clearing unpinned history"))
                rule
                row(String(localized: "Diagnostics", comment: "Diagnostics row name")) {
                    Button(String(localized: "Copy diagnostics", comment: "Copy content-free diagnostics")) {
                        Task { await session.copyDiagnostics() }
                    }
                }
                note(String(localized: "Includes versions, settings, counts and timings. Never includes clipboard content.", comment: "Content-free diagnostic report description"))
                rule
                row(String(localized: "Delete everything", comment: "Delete all history row")) {
                    SettingsDestructiveButton(title: String(localized: "Delete everything…", comment: "Show irreversible history deletion confirmation")) {
                        Task { await session.confirmHistoryChange(delete: true) }
                    }
                    .disabled(!session.historyReady || session.editingHistory)
                }
                note(String(localized: "Includes pins and the encryption key.", comment: "Scope of deleting everything"))
            }
            if let notice = session.notice {
                Text(notice).font(.system(size: 12)).foregroundStyle(palette.muted).frame(minHeight: 24)
            }
        }
    }

    private var storageDescription: String {
        guard let storage = session.storage else {
            return String(localized: "Storage information unavailable", comment: "No disk usage stats are available")
        }
        let size = ByteCountFormatter.string(fromByteCount: Int64(storage.bytes), countStyle: .decimal)
        return String(localized: "\(size) of 1 GB · \(storage.items) items · \(storage.pinned) pinned", comment: "History storage usage, item count and pinned count")
    }

    private var detectionDisclosure: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { detectsExpanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(detectsExpanded ? 90 : 0))
                        .frame(width: 16).accessibilityHidden(true)
                    Text(String(localized: "What is detected?", comment: "Disclosure of secret detection rules"))
                }
                .frame(minHeight: 24)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(detectsExpanded ? .isSelected : [])
            if detectsExpanded {
                VStack(alignment: .leading, spacing: 8) {
                    noteText(String(localized: "API keys and tokens for OpenAI, Anthropic, GitHub and AWS; JWTs and PEM private keys.", comment: "Supported token and key patterns"))
                    noteText(String(localized: "Database URLs containing passwords, and .env entries containing keys or passwords.", comment: "Database and environment secret patterns"))
                    if session.preferences.recordConcealed {
                        noteText(String(localized: "Pattern detection checks text, not images or files. Concealed copies from password managers and copies from the apps below are also kept secret.", comment: "Pattern detection is text-only; explicit signals are independent"))
                    } else {
                        noteText(String(localized: "Pattern detection checks text, not images or files.", comment: "Scope of automatic secret pattern detection"))
                    }
                }
            }
        }
        .font(.system(size: 12)).foregroundStyle(palette.muted)
        .padding(.horizontal, 16).padding(.bottom, 8)
    }

    private var appList: some View {
        let apps = session.preferences.alwaysSecretApps.sorted().map(SecretAppRow.init)
        return VStack(alignment: .leading, spacing: 4) {
            Text(String(localized: "Always-secret apps", comment: "Configured app list heading"))
                .font(.system(size: 12)).frame(minHeight: 24)
            VStack(spacing: 0) {
                if apps.isEmpty {
                    noteText(String(localized: "No apps added.\nUse + to choose an app.", comment: "Empty always-secret app list"))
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
                    appTool("plus", name: String(localized: "Add an always-secret app", comment: "App picker button accessibility label")) {
                        Task { if let app = await session.selectApp() { selectedApp = app } }
                    }
                    Rectangle().fill(palette.line).frame(width: 1, height: 28)
                    appTool("minus", name: String(localized: "Remove selected app", comment: "Always-secret app remove button accessibility label")) {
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
        .padding(.horizontal, 16)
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
            Text(action.title).frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Button {
                    shortcuts.beginRecording(action)
                } label: {
                    ZStack(alignment: .trailing) {
                        Group {
                            if recording {
                                Text(String(localized: "Type a shortcut…", comment: "Shortcut recording prompt"))
                                    .font(.system(size: 12)).foregroundStyle(palette.muted)
                            } else if let value {
                                SettingsKeycaps(binding: value).accessibilityHidden(true)
                            } else {
                                Text(Self.notSet).font(.system(size: 12)).foregroundStyle(palette.muted)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        if conflict != nil { SettingsWarningIcon().padding(.trailing, 8).accessibilityHidden(true) }
                    }
                    .frame(width: 192, height: 32)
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
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(action.title)
                .accessibilityValue(recording
                    ? String(localized: "Type a shortcut…", comment: "Shortcut recording prompt")
                    : value?.display ?? Self.notSet)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("SettingsBody")) } action: { frame in
                    shortcuts.setFrame(frame, for: action)
                }
                if let conflict { warning(conflict) }
            }
            .frame(width: 192)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private static var notSet: String { String(localized: "Not set", comment: "Shortcut not configured") }
    private static func expiryTitle(_ seconds: Int) -> String {
        switch seconds {
        case 0: String(localized: "Never", comment: "Do not automatically delete secrets")
        case 3_600: String(localized: "1 hour", comment: "Secret expiry option")
        case 28_800: String(localized: "8 hours", comment: "Secret expiry option")
        case 86_400: String(localized: "24 hours", comment: "Secret expiry option")
        case 604_800: String(localized: "7 days", comment: "Secret expiry option")
        default: String(localized: "\(seconds) seconds", comment: "Custom secret expiry option already stored in preferences")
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

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 16) {
            Text(title).frame(maxWidth: .infinity, minHeight: 24, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            control()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .frame(minHeight: 40)
    }

    private func switchRow(_ title: String, isOn: Binding<Bool>) -> some View {
        Toggle(title, isOn: isOn)
            .toggleStyle(SettingsSwitchStyle())
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(minHeight: 40)
    }

    private func note(_ text: String, size: CGFloat = 12) -> some View {
        noteText(text, size: size).padding(.horizontal, 16).padding(.bottom, 8)
    }
    private func noteText(_ text: String, size: CGFloat = 12) -> some View {
        Text(text).font(.system(size: size)).foregroundStyle(palette.muted).lineSpacing(8)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 24, alignment: .leading)
    }
    private func warning(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            SettingsWarningIcon()
                .accessibilityHidden(true)
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            Text(text).font(.system(size: 12)).lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true).frame(minHeight: 24, alignment: .leading)
        }
        .foregroundStyle(palette.ink)
    }
    private var rule: some View { Rectangle().fill(palette.line).frame(height: 1).accessibilityHidden(true) }
}

struct SettingsKeycaps: View {
    let binding: ShortcutBinding
    private var palette = SettingsPalette()

    init(binding: ShortcutBinding) { self.binding = binding }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(binding.keycaps.enumerated()), id: \.offset) { _, key in
                Text(key).padding(.horizontal, 4).frame(minWidth: 20, minHeight: 24)
                    .background(palette.paper, in: RoundedRectangle(cornerRadius: 4))
                    .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(palette.border, lineWidth: 1) }
                    .shadow(color: .black.opacity(0.12), radius: 1, y: 1)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(binding.display)
    }
}

struct SettingsWarningIcon: View {
    var body: some View {
        Image(systemName: "exclamationmark.triangle").font(.system(size: 13))
            .frame(width: 16, height: 24)
    }
}

private struct SettingsSwitchStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var palette = SettingsPalette()

    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 16) {
                configuration.label.frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : palette.switchOff)
                    .overlay { Capsule().strokeBorder(configuration.isOn ? Color.accentColor : palette.border, lineWidth: 1) }
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 16, height: 16).shadow(color: .black.opacity(0.18), radius: 1, y: 1)
                            .padding(.horizontal, 2)
                    }
                    .frame(width: 32, height: 20)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isOn)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.switch)
        }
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
        case "com.apple.Passwords": String(localized: "Passwords", comment: "Default always-secret app when unavailable")
        case "com.apple.keychainaccess": String(localized: "Keychain Access", comment: "Default always-secret app when unavailable")
        default: String(localized: "Unavailable app", comment: "An always-secret app could not be found")
        }
        name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? url?.deletingPathExtension().lastPathComponent
            ?? fallback
        icon = url.map { NSWorkspace.shared.icon(forFile: $0.path) }
    }
}

private extension View {
    func settingsPopup() -> some View {
        pickerStyle(.menu).labelsHidden().fixedSize(horizontal: true, vertical: false).frame(maxWidth: 192, minHeight: 28, alignment: .trailing)
    }
}
