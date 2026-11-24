import AppKit
import Carbon
import ClipnoirCore
import OSLog

enum HistoryAlertChoice {
    case cancel, confirm, retry, reset, quit, releasePage
}

struct HistoryAlertAction {
    let choice: HistoryAlertChoice
    let title: String
    var destructive = false
}

enum HistoryAlertCopy {
    static var clearTitle: String { L10n.text("Clear history?", comment: "Clear unpinned history confirmation title") }
    static var clearMessage: String {
        L10n.text("Unpinned items will be removed. Your pinned items will be kept.", comment: "Clear history confirmation explanation")
    }
    static var clearButton: String { L10n.text("Clear History", comment: "Confirm clearing unpinned history") }
    static var cancelButton: String { L10n.text("Cancel", comment: "Cancel the operation") }
}

@MainActor
final class HistoryAlertPresenter {
    private let defaults: UserDefaults
    private let captureVisible: Bool
    private var panel: HistoryAlertPanel?
    var window: NSWindow? { panel }
    var isPresenting: Bool { panel != nil }

    init(defaults: UserDefaults = .standard, captureVisible: Bool = false) {
        self.defaults = defaults
        self.captureVisible = captureVisible
    }

    func show(title: String, message: String, actions: [HistoryAlertAction],
              defaultChoice: HistoryAlertChoice = .cancel, parent: NSWindow? = nil, caution: Bool = false) async -> HistoryAlertChoice {
        guard panel == nil else { return .cancel }
        let alert = HistoryAlertPanel(title: title, message: message, actions: actions, defaultChoice: defaultChoice,
                                      caution: caution, attached: parent != nil)
        panel = alert
        SettingsDefaults.applyCaptureProtection(defaults, to: alert, captureVisible: captureVisible)
        return await withCheckedContinuation { continuation in
            alert.onChoice = { [weak self] choice in
                if let parent {
                    parent.endSheet(alert, returnCode: choice == .cancel ? .cancel : .OK)
                } else {
                    self?.panel = nil
                    continuation.resume(returning: choice)
                }
            }
            if let parent {
                parent.beginSheet(alert) { [weak self] response in
                    alert.onChoice = nil
                    alert.orderOut(nil)
                    self?.panel = nil
                    continuation.resume(returning: response == .OK ? .confirm : .cancel)
                }
            } else {
                alert.present()
            }
        }
    }
}

@MainActor
final class HistoryAlertPanel: NSPanel {
    var onChoice: ((HistoryAlertChoice) -> Void)?
    private static let width: CGFloat = 464
    private static let padding: CGFloat = 24
    private var actions: [HistoryAlertAction] = []
    private var defaultChoice: HistoryAlertChoice?
    private var escapeChoice: HistoryAlertChoice?
    private let attached: Bool
    private let persistent: Bool
    private var buttons: [NSButton] = []
    private weak var bodyLabel: NSTextField?
    private weak var progressBar: NSProgressIndicator?
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "history-alert")

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(title: String, message: String, actions: [HistoryAlertAction], defaultChoice: HistoryAlertChoice,
         caution: Bool = false, attached: Bool = false, persistent: Bool = false) {
        self.attached = attached
        self.persistent = persistent
        super.init(contentRect: .zero, styleMask: attached ? .borderless : [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        self.title = L10n.text("Clipnoir", comment: "Title of alert windows")
        if attached { setAccessibilityRole(.sheet) }
        else { setAccessibilitySubrole(.dialog) }
        level = .modalPanel
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        sharingType = .none
        if !attached { collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary] }
        setContent(title: title, message: message, actions: actions, defaultChoice: defaultChoice, caution: caution)
    }

    func setContent(title: String, message: String, actions: [HistoryAlertAction], defaultChoice: HistoryAlertChoice?,
                    escapeChoice: HistoryAlertChoice? = .cancel, caution: Bool = false, progress: Double? = nil) {
        self.actions = actions
        self.defaultChoice = defaultChoice
        self.escapeChoice = escapeChoice
        let width = Self.width
        let padding = Self.padding
        let contentWidth = width - 2 * padding
        let heading = Self.makeLabel(title, font: .systemFont(ofSize: 17, weight: .semibold), width: contentWidth)
        let body = Self.makeLabel(message, font: .systemFont(ofSize: 13), width: contentWidth)
        let buttonHeight: CGFloat = 24
        let iconSize: CGFloat = 48
        let progressHeight: CGFloat = progress == nil ? 0 : 20
        let actionsHeight: CGFloat = actions.isEmpty ? 0 : 24 + buttonHeight
        let height = 2 * padding + iconSize + 16 + heading.frame.height + 8 + body.frame.height + progressHeight + actionsHeight
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        let origin = isVisible ? NSPoint(x: frame.minX, y: frame.maxY - height) : frame.origin
        setFrame(NSRect(origin: origin, size: rect.size), display: false, animate: false)
        let surface = HistoryAlertSurface(frame: rect)
        let iconRect = NSRect(x: (width - iconSize) / 2, y: height - padding - iconSize, width: iconSize, height: iconSize)
        let appIcon = NSImageView(image: NSApp.applicationIconImage)
        appIcon.imageScaling = .scaleProportionallyUpOrDown
        appIcon.setAccessibilityElement(false)
        if caution {
            let triangle = NSImageView(image: NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: nil)
                ?? NSImage())
            triangle.imageScaling = .scaleProportionallyUpOrDown
            triangle.contentTintColor = .labelColor
            triangle.setAccessibilityElement(false)
            triangle.frame = iconRect
            surface.addSubview(triangle)

            let badgeSize: CGFloat = 24
            let outline: CGFloat = 2
            let badgeRect = NSRect(x: iconRect.maxX + 4 - badgeSize, y: iconRect.minY - 4, width: badgeSize, height: badgeSize)
            let badge = NSBox(frame: badgeRect.insetBy(dx: -outline, dy: -outline))
            badge.boxType = .custom
            badge.borderWidth = 0
            badge.contentViewMargins = .zero
            badge.fillColor = .textBackgroundColor
            badge.cornerRadius = 6 + outline
            badge.setAccessibilityElement(false)
            appIcon.frame = NSRect(x: outline, y: outline, width: badgeSize, height: badgeSize)
            badge.addSubview(appIcon)
            surface.addSubview(badge)
        } else {
            appIcon.frame = iconRect
            surface.addSubview(appIcon)
        }
        heading.frame.origin = NSPoint(x: padding, y: iconRect.minY - 16 - heading.frame.height)
        heading.setAccessibilityRole(.headingRole)
        body.frame.origin = NSPoint(x: padding, y: heading.frame.minY - 8 - body.frame.height)
        for view in [heading, body] { surface.addSubview(view) }
        bodyLabel = body
        if let progress {
            let bar = NSProgressIndicator(frame: NSRect(x: padding, y: body.frame.minY - progressHeight,
                                                         width: contentWidth, height: 16))
            bar.style = .bar
            bar.isIndeterminate = false
            bar.maxValue = 1
            bar.doubleValue = progress
            surface.addSubview(bar)
            progressBar = bar
        } else {
            progressBar = nil
        }
        contentView = surface
        defaultButtonCell = nil
        initialFirstResponder = nil

        let spacing: CGFloat = 8
        let buttonWidth = (contentWidth - spacing * CGFloat(actions.count - 1)) / CGFloat(max(1, actions.count))
        buttons = actions.enumerated().map { index, action in
            let button = HistoryAlertButton(frame: NSRect(x: padding + CGFloat(index) * (buttonWidth + spacing),
                                                          y: padding, width: buttonWidth, height: buttonHeight))
            button.title = action.title
            button.setAccessibilityLabel(action.title)
            button.bezelStyle = .rounded
            button.hasDestructiveAction = action.destructive
            if action.destructive {
                button.attributedTitle = NSAttributedString(string: action.title, attributes: [.foregroundColor: NSColor.systemRed])
            }
            button.tag = index
            button.target = self
            button.action = #selector(choose(_:))
            surface.addSubview(button)
            if action.choice == defaultChoice {
                button.keyEquivalent = "\r"
                defaultButtonCell = button.cell as? NSButtonCell
                initialFirstResponder = button
            }
            return button
        }
        if initialFirstResponder == nil { initialFirstResponder = buttons.first }
        autorecalculatesKeyViewLoop = false
        for index in buttons.indices { buttons[index].nextKeyView = buttons[(index + 1) % buttons.count] }
        if isKeyWindow { makeFirstResponder(initialFirstResponder) }
    }

    required init?(coder: NSCoder) { nil }

    private static func makeLabel(_ text: String, font: NSFont, width: CGFloat) -> NSTextField {
        let label = NSTextField(wrappingLabelWithString: text)
        label.isSelectable = false
        label.attributedStringValue = labelText(text, font: font)
        label.setAccessibilityLabel(text)
        let height = label.attributedStringValue.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude),
                                                               options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        label.frame.size = NSSize(width: width, height: ceil(height))
        return label
    }

    private static func labelText(_ text: String, font: NSFont) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.minimumLineHeight = 24
        return NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph
        ])
    }

    func updateProgress(_ progress: Double, message: String) {
        progressBar?.doubleValue = progress
        bodyLabel?.attributedStringValue = Self.labelText(message, font: .systemFont(ofSize: 13))
        bodyLabel?.setAccessibilityLabel(message)
    }

    func present() {
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            setFrameOrigin(NSPoint(x: (area.midX - frame.width / 2).rounded(), y: (area.midY - frame.height / 2).rounded()))
        }
        makeFirstResponder(initialFirstResponder)
        makeKeyAndOrderFront(nil)
        logger.info("alert_active=\(NSApp.isActive, privacy: .public) alert_key=\(self.isKeyWindow, privacy: .public)")
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let modifiers = ShortcutModifiers(event.modifierFlags)
            switch (modifiers, Int(event.keyCode)) {
            case ([], kVK_Return), ([], kVK_ANSI_KeypadEnter):
                if let defaultChoice { finish(defaultChoice); return }
            case ([], kVK_Escape):
                if let escapeChoice { finish(escapeChoice) }
                return
            case ([], kVK_Tab), (.shift, kVK_Tab): moveFocus(backward: modifiers == .shift); return
            default: break
            }
        }
        super.sendEvent(event)
    }

    private func moveFocus(backward: Bool) {
        guard let current = buttons.firstIndex(where: { $0 === firstResponder }) else {
            makeFirstResponder(initialFirstResponder)
            return
        }
        let step = backward ? -1 : 1
        makeFirstResponder(buttons[(current + step + buttons.count) % buttons.count])
    }

    override func resignKey() {
        super.resignKey()
        if !attached, !persistent { finish(.cancel) }
    }

    @objc private func choose(_ sender: NSButton) {
        finish(actions[sender.tag].choice)
    }

    private func finish(_ choice: HistoryAlertChoice) {
        guard let onChoice else { return }
        if persistent { onChoice(choice); return }
        self.onChoice = nil
        if !attached, isVisible { orderOut(nil) }
        onChoice(choice)
    }
}

@MainActor
private final class HistoryAlertButton: NSButton {
    override var acceptsFirstResponder: Bool { isEnabled }
}

@MainActor
private final class HistoryAlertSurface: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
        NSColor.textBackgroundColor.setFill()
        shape.fill()
        let edge = DisplayAccessibility.shared.increaseContrast ? NSColor.labelColor : .separatorColor
        edge.setStroke()
        shape.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
