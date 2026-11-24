import AppKit
import ClipnoirCore
import OSLog

extension NSColor {
    static let shareAmber = NSColor(srgbRed: 242.0 / 255, green: 162.0 / 255, blue: 58.0 / 255, alpha: 1)
}

@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    enum ShareModeSource: String { case hotkey, menu }

    private let item: NSStatusItem?
    let button: NSButton
    let menu = NSMenu()
    private let model: HistoryModel
    private let alerts: HistoryAlertPresenter
    private let updates: UpdateCheck
    private let showUpdate: (UpdateRelease) -> Void
    private let watcher: PasteboardWatcher?
    private let openPanel: () -> Void
    private let closePanel: () -> Void
    private let openSettings: () -> Void
    private let shareModeChanged: (Bool) -> Void
    private let showFailure: () -> Void
    private(set) var shareMode: Bool
    private var share: NSMenuItem!
    private var pause: NSMenuItem!
    private var ignore: NSMenuItem!
    private var clear: NSMenuItem!
    private var update: NSMenuItem!
    private var clearing = false
    private var failure: NSMenuItem!
    private static let pausedOpacity: CGFloat = 0.4
    private let normalImage = StatusMenu.glyph(opacity: 1)
    private lazy var pausedImage = StatusMenu.glyph(opacity: Self.pausedOpacity)
    private lazy var shareImage = StatusMenu.glyph(opacity: 1, tint: .shareAmber)
    private lazy var sharePausedImage = StatusMenu.glyph(opacity: Self.pausedOpacity, tint: .shareAmber)
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Clipnoir", category: "share-mode")

    init(model: HistoryModel, alerts: HistoryAlertPresenter, watcher: PasteboardWatcher?,
         shareMode: Bool, statusBar: NSStatusBar? = .system, openPanel: @escaping () -> Void,
         shareModeChanged: @escaping (Bool) -> Void, showFailure: @escaping () -> Void,
         openSettings: @escaping () -> Void = {}, closePanel: @escaping () -> Void = {}, updates: UpdateCheck = UpdateCheck(),
         showUpdate: @escaping (UpdateRelease) -> Void = { _ in }) {
        let item = statusBar?.statusItem(withLength: NSStatusItem.squareLength)
        self.item = item
        button = item?.button ?? NSButton()
        self.alerts = alerts
        self.updates = updates
        self.showUpdate = showUpdate
        self.model = model; self.watcher = watcher; self.openPanel = openPanel; self.showFailure = showFailure
        self.closePanel = closePanel
        self.shareMode = shareMode
        self.shareModeChanged = shareModeChanged
        self.openSettings = openSettings
        super.init()
        menu.delegate = self; menu.autoenablesItems = false
        _ = add(L10n.text("Open Clipnoir", comment: "Open history menu item"), #selector(open))
        share = add(L10n.text("Share Mode", comment: "Toggle share mode menu item"), #selector(toggleShareFromMenu(_:)))
        share.state = shareMode ? .on : .off
        menu.addItem(.separator())
        pause = add(L10n.text("Pause Capture", comment: "Toggle capture menu item"), #selector(togglePause))
        ignore = add(L10n.text("Ignore Next Copy", comment: "Skip one clipboard change menu item"), #selector(ignoreNext))
        clear = add(L10n.text("Clear History…", comment: "Ask to remove unpinned history menu item"), #selector(clearHistory))
        menu.addItem(.separator())
        update = add("", #selector(openUpdate))
        update.isHidden = true
        _ = add(L10n.text("Settings…", comment: "Open the Settings window"), #selector(settings), key: ",")
        failure = add(L10n.text("History Unavailable…", comment: "Reopen history failure alert"), #selector(showHistoryFailure))
        menu.addItem(.separator())
        _ = add(L10n.text("menu.quit", comment: "Quit menu item"), #selector(quit), key: "q")
        button.target = self; button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        watcher?.onChange = { [weak self] in
            self?.updateCaptureItems()
            self?.updateIcon()
        }
        updateIcon()
    }

    func setShortcuts(_ shortcuts: [ShortcutAction: ShortcutBinding]) {
        if let open = menu.items.first {
            for (action, item) in [(ShortcutAction.openPanel, open), (.shareMode, share!), (.pauseCapture, pause!), (.ignoreNext, ignore!)] {
                if let binding = shortcuts[action] { binding.setKeyEquivalent(on: item) }
                else { item.keyEquivalent = ""; item.keyEquivalentModifierMask = [] }
            }
        }
    }

    private func add(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        updateCaptureItems()
        clear.isEnabled = !clearing && model.state == .ready && model.index.hasUnpinnedItems
        failure.isHidden = model.failure == nil
        if case .available(let release) = updates.state {
            update.title = L10n.text("Update Available: \(release.version)…", comment: "Status menu command to open the update alert")
            update.isHidden = false
        } else {
            update.isHidden = true
        }
    }

    private func updateCaptureItems() {
        let paused = watcher?.state.paused == true
        pause.state = paused ? .on : .off
        ignore.state = watcher?.state.ignoreNext == true ? .on : .off
        pause.isEnabled = model.state == .ready && watcher != nil
        ignore.isEnabled = pause.isEnabled && (!paused || ignore.state == .on)
    }

    func toggleShareMode(source: ShareModeSource) {
        shareMode.toggle()
        share.state = shareMode ? .on : .off
        updateIcon()
        logger.notice("share_mode=\(self.shareMode ? "on" : "off", privacy: .public) source=\(source.rawValue, privacy: .public)")
        shareModeChanged(shareMode)
    }

    private func updateIcon() {
        let paused = watcher?.state.paused == true
        let state = MenuBarState.resolve(shareMode: shareMode, paused: paused)
        switch state {
        case .normal: button.image = normalImage
        case .paused: button.image = pausedImage
        case .share: button.image = shareImage
        case .sharePaused: button.image = sharePausedImage
        }
        let label = switch (shareMode, paused) {
        case (true, true): L10n.text("Clipnoir, share mode on, capture paused", comment: "Status item accessibility label when both states are active")
        case (true, false): L10n.text("Clipnoir, share mode on", comment: "Share mode status item accessibility label")
        case (false, true): L10n.text("Clipnoir, capture paused", comment: "Paused status item accessibility label")
        case (false, false): L10n.text("Clipnoir", comment: "Status item accessibility label")
        }
        if button.accessibilityLabel() != label {
            button.setAccessibilityLabel(label)
            NSAccessibility.post(element: button, notification: .titleChanged)
        }
    }

    @objc private func clicked() {
        guard let item else { return }
        closePanel()
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags.intersection([.option, .shift, .command, .control]) ?? []
        if event?.type != .rightMouseUp && !flags.contains(.control) {
            if flags == [.option, .shift] { ignoreNext(); return }
            if flags == [.option] { togglePause(); return }
        }
        // Keep the menu attached through tracking, including accessibility selection.
        item.menu = menu
        button.performClick(nil)
    }
    func menuDidClose(_ menu: NSMenu) { item?.menu = nil }

    @objc private func open() { openPanel() }
    @objc private func settings() { openSettings() }
    @objc private func openUpdate() {
        if case .available(let release) = updates.state { showUpdate(release) }
    }
    @objc private func toggleShareFromMenu(_ sender: NSMenuItem) { toggleShareMode(source: .menu) }
    @objc func togglePause() {
        guard model.state == .ready, let watcher else { return }
        watcher.setPaused(!watcher.state.paused)
    }
    @objc func ignoreNext() {
        guard model.state == .ready else { return }
        watcher?.toggleIgnoreNext()
    }
    @objc private func clearHistory() {
        guard !clearing, model.state == .ready, model.index.hasUnpinnedItems else { return }
        clearing = true
        Task {
            defer { clearing = false }
            guard await confirmClearHistory() else { return }
            do { try await model.clearUnpinned() }
            catch { NSSound.beep() }
        }
    }
    private func confirmClearHistory() async -> Bool {
        await alerts.show(
            title: HistoryAlertCopy.clearTitle,
            message: HistoryAlertCopy.clearMessage,
            actions: [
                .init(choice: .confirm, title: HistoryAlertCopy.clearButton, destructive: true),
                .init(choice: .cancel, title: HistoryAlertCopy.cancelButton)
            ]
        ) == .confirm
    }
    @objc private func showHistoryFailure() { showFailure() }
    @objc private func quit() { NSApp.terminate(nil) }

    static func glyph(opacity: CGFloat, tint: NSColor? = nil) -> NSImage? {
        let data = ["clipnoir-menubar-18", "clipnoir-menubar-18@2x"].compactMap { name -> Data? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return try? Data(contentsOf: url)
        }
        if data.count == 2, let image = glyph(imageData: data, opacity: opacity, tint: tint) { return image }
        guard var fallback = NSImage(systemSymbolName: "clipboard", accessibilityDescription: nil) else { return nil }
        if let tint {
            guard let colored = fallback.withSymbolConfiguration(.init(paletteColors: [tint])) else { return nil }
            fallback = colored
        }
        fallback.isTemplate = tint == nil
        guard opacity != 1 else { return fallback }
        let dimmed = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            fallback.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        dimmed.isTemplate = fallback.isTemplate
        return dimmed
    }

    /// Accept source data separately so both optical cuts can be tested without a bundle.
    static func glyph(imageData: [Data], opacity: CGFloat, tint: NSColor? = nil) -> NSImage? {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        for data in imageData {
            guard let source = NSBitmapImageRep(data: data) else { return nil }
            let rep: NSBitmapImageRep
            if opacity == 1, tint == nil {
                rep = source
            } else {
                // Render into a known RGBA space. Per-pixel NSColor conversion is
                // unsupported for the kit PNGs' calibrated color space and logs errors.
                guard let cgImage = source.cgImage, let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
                      let context = CGContext(data: nil, width: source.pixelsWide, height: source.pixelsHigh,
                        bitsPerComponent: 8, bytesPerRow: source.pixelsWide * 4,
                        space: colorSpace,
                        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return nil }
                context.setAlpha(opacity)
                context.setBlendMode(.copy)
                let bounds = CGRect(x: 0, y: 0, width: source.pixelsWide, height: source.pixelsHigh)
                context.draw(cgImage, in: bounds)
                if let tint {
                    context.setAlpha(1)
                    context.setBlendMode(.sourceIn)
                    context.setFillColor(tint.cgColor)
                    context.fill(bounds)
                }
                guard let rendered = context.makeImage() else { return nil }
                rep = NSBitmapImageRep(cgImage: rendered)
            }
            rep.size = size
            image.addRepresentation(rep)
        }
        image.isTemplate = tint == nil
        return image
    }
}
