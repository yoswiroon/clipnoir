import AppKit
import ClipnoirCore
import SwiftUI

enum FirstRunCopy {
    static var granted: String {
        L10n.text("Clipnoir can paste for you", comment: "First-run Accessibility status when trusted")
    }
    static var noticed: String {
        L10n.text("Clipnoir opened. You’re all set.", comment: "First-run confirmation after the history shortcut worked")
    }
}

struct FirstRunView: View {
    @Bindable var session: FirstRunSession
    let windowTitle: String
    let icon: NSImage
    let glyph: NSImage?
    let action: (FirstRunWindowController.Action) -> Void
    private var palette = SettingsPalette()

    private var step: FirstRunFlow.Step { session.flow.step }
    private var isThai: Bool { L10n.current.language == .thai }
    private var openShortcut: ShortcutBinding? { session.shortcuts.active[.openPanel] }
    private var shareShortcut: ShortcutBinding? { session.shortcuts.active[.shareMode] }

    init(session: FirstRunSession, windowTitle: String, icon: NSImage, glyph: NSImage?,
         action: @escaping (FirstRunWindowController.Action) -> Void) {
        self.session = session
        self.windowTitle = windowTitle
        self.icon = icon
        self.glyph = glyph
        self.action = action
    }

    var body: some View {
        VStack(spacing: 0) {
            titlebar
            VStack(spacing: 0) {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 64, height: 64)
                    .accessibilityHidden(true)
                    .padding(.bottom, 8)
                Text(title).font(.system(size: 17, weight: .semibold)).frame(minHeight: 28)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 8)
                switch step {
                case .welcome: welcome
                case .accessibility(let permission): accessibilityStep(permission)
                case .ready(let copyOnly, let noticed): ready(copyOnly: copyOnly, noticed: noticed)
                }
                Spacer(minLength: 24)
                footer
            }
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
        }
        .background(palette.paper)
        .foregroundStyle(palette.ink)
        .font(.system(size: 13))
        .multilineTextAlignment(.center)
    }

    private var titlebar: some View {
        Rectangle().fill(.clear)
            .background {
                if DisplayAccessibility.shared.increaseContrast { palette.paper }
                else if DisplayAccessibility.shared.reduceTransparency { palette.base }
                else { Rectangle().fill(.regularMaterial).background(palette.base) }
            }
            .overlay {
                Text(windowTitle).font(.system(size: 13, weight: .semibold))
            }
            .overlay(alignment: .bottom) { rule }
            .frame(height: 32)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var title: String {
        switch step {
        case .welcome: L10n.text("Welcome to Clipnoir", comment: "First-run welcome heading")
        case .accessibility: L10n.text("Let Clipnoir paste for you", comment: "First-run Accessibility heading")
        case .ready: L10n.text("Ready", comment: "First-run final step heading")
        }
    }

    private var welcome: some View {
        VStack(spacing: 0) {
            paragraph(L10n.text("Clipnoir keeps a history of what you copy on this Mac, with secrets hidden from people watching your screen.", comment: "First-run introduction"))
            menuIllustration.padding(.top, 24)
            if let openShortcut {
                shortcutPrompt(L10n.text("Or open it with", comment: "First-run introduction to the active history shortcut"),
                               binding: openShortcut)
                    .padding(.top, 16)
            }
        }
    }

    private var menuIllustration: some View {
        VStack(alignment: .trailing, spacing: 0) {
            HStack(spacing: 16) {
                Spacer(minLength: 0)
                Image(systemName: "wifi").frame(width: 16)
                    .foregroundStyle(palette.muted)
                Image(systemName: "battery.75percent").frame(width: 16)
                    .foregroundStyle(palette.muted)
                menuGlyph(size: 24, color: palette.ink)
                Text(verbatim: "09:41").font(.system(size: 12).monospacedDigit()).frame(width: 48)
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            .background(palette.paper, in: RoundedRectangle(cornerRadius: 6))
            .overlay { RoundedRectangle(cornerRadius: 6).strokeBorder(palette.border, lineWidth: 1) }
            Rectangle().fill(palette.muted).frame(width: 1, height: 16)
                .padding(.trailing, 92)
            paragraph(L10n.text("Find Clipnoir here", comment: "First-run label pointing to the icon in the illustrated menu bar"), size: 12)
                .foregroundStyle(palette.muted)
                .padding(.trailing, 56)
        }
        .padding(.horizontal, 24)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Find the Clipnoir icon in the menu bar.", comment: "VoiceOver description of the first-run menu bar illustration"))
        .accessibilityAddTraits(.isStaticText)
    }

    private func accessibilityStep(_ permission: FirstRunFlow.Permission) -> some View {
        VStack(spacing: 0) {
            paragraph(L10n.text("Press Return or click an item to paste it into the app you’re using.", comment: "First-run auto-paste benefit"))
            paragraph(L10n.text("Accessibility is used only to press ⌘V for you. Clipnoir does not read your screen or what you type.", comment: "First-run explanation of the scope of Accessibility access"), size: 12)
                .foregroundStyle(palette.muted)
                .padding(.top, 8)
            statusRow(permission == .granted ? FirstRunCopy.granted
                      : L10n.text("Waiting for permission…", comment: "First-run Accessibility status while untrusted"),
                      checked: permission == .granted, bordered: true)
                .padding(.top, 16)
            if permission == .troubleshooting {
                troubleshooting.padding(.top, 16)
            } else if permission == .waiting {
                paragraph(L10n.text("Without it, Return or a click only copies. Then press ⌘V to paste.", comment: "First-run copy-only explanation"), size: 12)
                    .foregroundStyle(palette.muted)
                    .padding(.top, 8)
                paragraph(settingsPath, size: 11)
                    .foregroundStyle(palette.muted)
                    .padding(.top, 16)
            }
        }
    }

    private var troubleshooting: some View {
        HStack(alignment: .top, spacing: 8) {
            SettingsWarningIcon().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                paragraph(L10n.text("Turned it on, but auto-paste still isn’t available?", comment: "First-run stale Accessibility entry warning"), size: 12)
                VStack(alignment: .leading, spacing: 0) {
                    instruction(1, L10n.text("In Privacy & Security → Accessibility, select Clipnoir.", comment: "First step to repair stale Accessibility permission"))
                    instruction(2, L10n.text("Click −.", comment: "Remove the stale Clipnoir entry using the minus button"))
                    instruction(3, L10n.text("Turn it on again, or add Clipnoir with +.", comment: "Grant Accessibility again, using the plus button if needed"))
                }
                .padding(.leading, 8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.system(size: 12))
        .multilineTextAlignment(.leading)
    }

    private func instruction(_ number: Int, _ message: String) -> some View {
        HStack(alignment: .top, spacing: 4) {
            paragraph(L10n.text("\(number).", comment: "Ordinal prefix for a first-run troubleshooting instruction"), size: 12)
                .accessibilityHidden(true)
            paragraph(message, size: 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Instruction \(number): \(message)", comment: "VoiceOver label for a numbered first-run troubleshooting instruction"))
    }

    private var settingsPath: String {
        let segments = [
            L10n.text("System Settings", comment: "First-run Accessibility path, first segment"),
            L10n.text("→ Privacy & Security", comment: "First-run Accessibility path, second segment with leading arrow"),
            L10n.text("→ Accessibility", comment: "First-run Accessibility path, final segment with leading arrow")
        ]
        // Keep each arrow with its destination and wrap only between segments.
        return segments.map { $0.replacingOccurrences(of: " ", with: "\u{00A0}") }.joined(separator: " ")
    }

    private func ready(copyOnly: Bool, noticed: Bool) -> some View {
        VStack(spacing: 0) {
            if noticed {
                statusRow(FirstRunCopy.noticed, checked: true, bordered: false)
            } else if let openShortcut {
                shortcutPrompt(L10n.text("Copy anything, then press", comment: "First-run Ready prompt followed by the active history shortcut"),
                               binding: openShortcut)
            } else {
                paragraph(L10n.text("Copy anything, then open Clipnoir from the menu bar.", comment: "First-run Ready prompt when no history hotkey is registered"))
            }
            shareLine.padding(.top, 24)
            Toggle(L10n.text("Open Clipnoir at login", comment: "First-run launch at login checkbox"),
                   isOn: $session.flow.openAtLogin)
                .toggleStyle(.checkbox)
                .frame(minHeight: 24)
                .padding(.top, 24)
            Toggle(L10n.text("Check for updates automatically", comment: "Opt in to automatic update checks"),
                   isOn: $session.flow.checkForUpdates)
                .toggleStyle(.checkbox)
                .frame(minHeight: 24)
                .padding(.top, 8)
            Text(L10n.text("Only asks GitHub for the latest version.", comment: "First-run update check privacy note"))
                .font(.system(size: 11))
                .foregroundStyle(palette.muted)
                .frame(minHeight: 24)
                .lineLimit(1)
            if copyOnly {
                paragraph(L10n.text("Copy-only for now. Turn on auto-paste any time in Settings → General.", comment: "First-run Ready note when Accessibility was skipped or is unavailable"), size: 12)
                    .foregroundStyle(palette.muted)
                    .padding(.top, 16)
            }
        }
    }

    private var shareLine: some View {
        HStack(spacing: 8) {
            menuGlyph(size: 16, color: Color(nsColor: .shareAmber))
            if let shareShortcut {
                shortcutPrompt(L10n.text("Sharing your screen? Press", comment: "First-run prompt followed by the active share mode shortcut"),
                               binding: shareShortcut, size: 12)
            } else {
                paragraph(L10n.text("Share mode is available from the menu bar.", comment: "First-run share mode hint when no share mode hotkey is registered"), size: 12)
            }
        }
    }

    private func statusRow(_ message: String, checked: Bool, bordered: Bool) -> some View {
        HStack(spacing: 8) {
            Group {
                if checked { FirstRunCheck() }
                else {
                    Image(systemName: "clock").font(.system(size: 13))
                        .foregroundStyle(palette.muted)
                }
            }
            .frame(width: 16, height: 24)
            .accessibilityHidden(true)
            paragraph(message)
        }
        .padding(bordered ? 8 : 0)
        .frame(maxWidth: .infinity, minHeight: bordered ? 40 : 24)
        .overlay(alignment: .top) { if bordered { rule } }
        .overlay(alignment: .bottom) { if bordered { rule } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(message)
        .accessibilityAddTraits(.isStaticText)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Group {
                if step != .welcome {
                    Button(L10n.text("Back", comment: "First-run previous step")) { action(.back) }
                }
            }
            .frame(width: isThai ? 80 : 64, alignment: .leading)
            Text(L10n.text("Step \(step.number) of 3", comment: "First-run progress through three steps"))
                .font(.system(size: 11)).foregroundStyle(palette.muted)
                .fixedSize()
                .frame(minHeight: isThai ? 24 : nil)
                .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                if needsPermission {
                    Button(L10n.text("Not now", comment: "Skip Accessibility and use copy-only"),
                           action: { action(.skip) })
                }
                Button(action: { action(.advance) }) {
                    Text(defaultTitle)
                        .frame(minWidth: step.number == 2 ? 144 : nil)
                }
                .keyboardShortcut(.defaultAction)
            }
            .frame(minWidth: 240, alignment: .trailing)
        }
        .buttonStyle(.bordered)
        .controlSize(.large)
        .lineLimit(1)
        .frame(minHeight: 28)
    }

    private var needsPermission: Bool {
        if case .accessibility(let permission) = step { return permission != .granted }
        return false
    }

    private var defaultTitle: String {
        if needsPermission {
            return L10n.text("Open System Settings", comment: "Open the Accessibility privacy pane")
        }
        if case .ready = step {
            return L10n.text("Start using Clipnoir", comment: "Complete first run")
        }
        return L10n.text("Continue", comment: "Advance to the next first-run step")
    }

    private func shortcutPrompt(_ message: String, binding: ShortcutBinding, size: CGFloat = 13) -> some View {
        let _ = session.shortcuts.layoutRevision
        let keys = binding.keycaps
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                paragraph(message, size: size).fixedSize()
                SettingsKeycaps(keys: keys)
            }
            VStack(spacing: 8) {
                paragraph(message, size: size)
                SettingsKeycaps(keys: keys)
            }
        }
    }

    private func paragraph(_ value: String, size: CGFloat = 13) -> some View {
        Text(value).font(.system(size: size)).lineSpacing(isThai ? 12 : 8)
            .fixedSize(horizontal: false, vertical: true).frame(minHeight: 24)
    }

    private var rule: some View {
        Rectangle().fill(palette.border).frame(height: 1).accessibilityHidden(true)
    }

    private func menuGlyph(size: CGFloat, color: Color) -> some View {
        Group {
            if let glyph {
                Image(nsImage: glyph).renderingMode(.template).resizable().scaledToFit()
            }
        }
        .foregroundStyle(color)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct FirstRunCheck: View {
    @State private var end: CGFloat = 0

    var body: some View {
        Path { path in
            path.move(to: CGPoint(x: 2, y: 12))
            path.addLine(to: CGPoint(x: 6, y: 16))
            path.addLine(to: CGPoint(x: 14, y: 8))
        }
        .trim(from: 0, to: DisplayAccessibility.shared.reduceMotion ? 1 : end)
        .stroke(style: StrokeStyle(lineWidth: 1, lineCap: .round, lineJoin: .round))
        .onAppear {
            let animation: Animation? = DisplayAccessibility.shared.reduceMotion
                ? nil : .timingCurve(0.16, 1, 0.3, 1, duration: 0.18)
            withAnimation(animation) { end = 1 }
        }
    }
}
