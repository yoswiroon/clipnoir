import AppKit
import Carbon
import OSLog

enum HistoryAlertChoice {
    case cancel, confirm, retry, reset, quit
}

struct HistoryAlertAction {
    let choice: HistoryAlertChoice
    let title: String
    var destructive = false
}

@MainActor
final class HistoryAlertPresenter {
    private var panel: HistoryAlertPanel?
    var isPresenting: Bool { panel != nil }

    func show(title: String, message: String, actions: [HistoryAlertAction],
              defaultChoice: HistoryAlertChoice = .cancel) async -> HistoryAlertChoice {
        guard panel == nil else { return .cancel }
        let alert = HistoryAlertPanel(title: title, message: message, actions: actions, defaultChoice: defaultChoice)
        panel = alert
        return await withCheckedContinuation { continuation in
            alert.onChoice = { [weak self] choice in
                self?.panel = nil
                continuation.resume(returning: choice)
            }
            alert.present()
        }
    }
}

@MainActor
final class HistoryAlertPanel: NSPanel {
    var onChoice: ((HistoryAlertChoice) -> Void)?
    private let actions: [HistoryAlertAction]
    private let defaultChoice: HistoryAlertChoice
    private var buttons: [NSButton] = []
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "history-alert")

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(title: String, message: String, actions: [HistoryAlertAction], defaultChoice: HistoryAlertChoice) {
        self.actions = actions
        self.defaultChoice = defaultChoice
        let width: CGFloat = 464
        let padding: CGFloat = 24
        let contentWidth = width - 2 * padding
        let heading = Self.makeLabel(title, font: .systemFont(ofSize: 17, weight: .semibold), width: contentWidth)
        let body = Self.makeLabel(message, font: .systemFont(ofSize: 13), width: contentWidth)
        let buttonHeight: CGFloat = 24
        let iconSize: CGFloat = 48
        let height = 2 * padding + iconSize + 16 + heading.frame.height + 8 + body.frame.height + 24 + buttonHeight
        let rect = NSRect(x: 0, y: 0, width: width, height: height)
        super.init(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        self.title = title
        setAccessibilitySubrole(.dialog)
        level = .modalPanel
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = false
        sharingType = .none
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let surface = HistoryAlertSurface(frame: rect)
        let icon = NSImageView(image: NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.frame = NSRect(x: (width - iconSize) / 2, y: height - padding - iconSize, width: iconSize, height: iconSize)
        icon.setAccessibilityLabel(String(localized: "Clipnoir", comment: "App icon in history alerts"))
        heading.frame.origin = NSPoint(x: padding, y: icon.frame.minY - 16 - heading.frame.height)
        body.frame.origin = NSPoint(x: padding, y: heading.frame.minY - 8 - body.frame.height)
        for view in [icon, heading, body] { surface.addSubview(view) }
        contentView = surface

        let spacing: CGFloat = 8
        let buttonWidth = (contentWidth - spacing * CGFloat(actions.count - 1)) / CGFloat(actions.count)
        buttons = actions.enumerated().map { index, action in
            let button = HistoryAlertButton(frame: NSRect(x: padding + CGFloat(index) * (buttonWidth + spacing),
                                                          y: padding, width: buttonWidth, height: buttonHeight))
            button.title = action.title
            button.setAccessibilityLabel(action.title)
            button.bezelStyle = .rounded
            button.hasDestructiveAction = action.destructive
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
        autorecalculatesKeyViewLoop = false
        for index in buttons.indices { buttons[index].nextKeyView = buttons[(index + 1) % buttons.count] }
    }

    required init?(coder: NSCoder) { nil }

    private static func makeLabel(_ text: String, font: NSFont, width: CGFloat) -> NSTextField {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.minimumLineHeight = 24
        let value = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph
        ])
        let height = value.boundingRect(with: NSSize(width: width, height: .greatestFiniteMagnitude),
                                        options: [.usesLineFragmentOrigin, .usesFontLeading]).height
        let label = NSTextField(wrappingLabelWithString: text)
        label.attributedStringValue = value
        label.setAccessibilityLabel(text)
        label.frame.size = NSSize(width: width, height: ceil(height))
        return label
    }

    func present() {
        sharingType = (UserDefaults.standard.object(forKey: "hideFromCapture") as? Bool ?? true) ? .none : .readOnly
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
            switch Int(event.keyCode) {
            case kVK_Return, kVK_ANSI_KeypadEnter: finish(defaultChoice); return
            case kVK_Escape: finish(.cancel); return
            case kVK_Tab: moveFocus(backward: event.modifierFlags.contains(.shift)); return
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
        finish(.cancel)
    }

    @objc private func choose(_ sender: NSButton) {
        finish(actions[sender.tag].choice)
    }

    private func finish(_ choice: HistoryAlertChoice) {
        guard let onChoice else { return }
        self.onChoice = nil
        if isVisible { orderOut(nil) }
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
        NSColor.separatorColor.setStroke()
        shape.stroke()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }
}
