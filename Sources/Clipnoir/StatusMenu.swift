import AppKit
import ClipnoirCore
import ServiceManagement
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
    private let watcher: PasteboardWatcher?
    private let openPanel: () -> Void
    private let shareModeChanged: (Bool) -> Void
    private let showFailure: () -> Void
    private(set) var shareMode: Bool
    private var share: NSMenuItem!
    private var pause: NSMenuItem!
    private var ignore: NSMenuItem!
    private var clear: NSMenuItem!
    private var clearing = false
    private var grant: NSMenuItem!
    private var login: NSMenuItem!
    private var failure: NSMenuItem!
    private let normalImage = StatusMenu.glyph(opacity: 1)
    private lazy var pausedImage = StatusMenu.glyph(opacity: 0.4)
    private lazy var shareImage = StatusMenu.glyph(opacity: 1, tint: .shareAmber)
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Clipnoir", category: "share-mode")

    init(model: HistoryModel, alerts: HistoryAlertPresenter, watcher: PasteboardWatcher?,
         shareMode: Bool, statusBar: NSStatusBar? = .system, openPanel: @escaping () -> Void,
         shareModeChanged: @escaping (Bool) -> Void, showFailure: @escaping () -> Void) {
        let item = statusBar?.statusItem(withLength: NSStatusItem.squareLength)
        self.item = item
        button = item?.button ?? NSButton()
        self.alerts = alerts
        self.model = model; self.watcher = watcher; self.openPanel = openPanel; self.showFailure = showFailure
        self.shareMode = shareMode
        self.shareModeChanged = shareModeChanged
        super.init()
        menu.delegate = self; menu.autoenablesItems = false
        _ = add(String(localized: "Open Clipnoir", comment: "Open history menu item"), #selector(open))
        share = add(String(localized: "Share Mode", comment: "Toggle share mode menu item"), #selector(toggleShareFromMenu(_:)))
        GlobalShortcut.shareMode.setKeyEquivalent(on: share)
        share.state = shareMode ? .on : .off
        menu.addItem(.separator())
        pause = add(String(localized: "Pause Capture", comment: "Toggle capture menu item"), #selector(togglePause))
        ignore = add(String(localized: "Ignore Next Copy", comment: "Skip one clipboard change menu item"), #selector(ignoreNext))
        clear = add(String(localized: "Clear History…", comment: "Ask to remove unpinned history menu item"), #selector(clearHistory))
        menu.addItem(.separator())
        grant = add(String(localized: "Grant Accessibility…", comment: "Temporary permission menu item"), #selector(grantAccessibility))
        login = add(String(localized: "Open at Login", comment: "Toggle launch at login menu item"), #selector(toggleLogin))
        failure = add(String(localized: "History Unavailable…", comment: "Reopen history failure alert"), #selector(showHistoryFailure))
        menu.addItem(.separator())
        _ = add(String(localized: "Quit Clipnoir", comment: "Quit menu item"), #selector(quit), key: "q")
        button.target = self; button.action = #selector(clicked)
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        watcher?.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()
    }

    func setOpenShortcut(_ shortcut: GlobalShortcut?) {
        if let shortcut, let open = menu.items.first { shortcut.setKeyEquivalent(on: open) }
    }

    private func add(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
        entry.target = self
        return entry
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let paused = watcher?.state.paused == true
        pause.state = paused ? .on : .off
        ignore.state = watcher?.state.ignoreNext == true ? .on : .off
        pause.isEnabled = model.state == .ready && watcher != nil
        ignore.isEnabled = pause.isEnabled && !paused
        clear.isEnabled = !clearing && model.state == .ready && model.index.hasUnpinnedItems
        grant.isHidden = PasteEngine.trusted
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        failure.isHidden = model.failure == nil
    }

    func toggleShareMode(source: ShareModeSource) {
        shareMode.toggle()
        share.state = shareMode ? .on : .off
        updateIcon()
        logger.notice("share_mode=\(self.shareMode ? "on" : "off", privacy: .public) source=\(source.rawValue, privacy: .public)")
        shareModeChanged(shareMode)
    }

    private func updateIcon() {
        let state = MenuBarState.resolve(shareMode: shareMode, paused: watcher?.state.paused == true)
        let label: String
        switch state {
        case .normal:
            button.image = normalImage
            label = String(localized: "Clipnoir", comment: "Status item accessibility label")
        case .paused:
            button.image = pausedImage
            label = String(localized: "Clipnoir, capture paused", comment: "Paused status item accessibility label")
        case .share:
            button.image = shareImage
            label = String(localized: "Clipnoir, share mode on", comment: "Share mode status item accessibility label")
        }
        button.setAccessibilityLabel(label)
    }

    @objc private func clicked() {
        guard let item else { return }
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
    @objc private func toggleShareFromMenu(_ sender: NSMenuItem) { toggleShareMode(source: .menu) }
    @objc private func togglePause() {
        guard model.state == .ready, let watcher else { return }
        watcher.setPaused(!watcher.state.paused)
    }
    @objc private func ignoreNext() {
        guard model.state == .ready, let watcher, !watcher.state.paused else { return }
        watcher.armIgnoreNext()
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
            title: String(localized: "Clear history?", comment: "Clear unpinned history confirmation title"),
            message: String(localized: "Unpinned items will be removed. Your pinned items will be kept.", comment: "Clear history confirmation explanation"),
            actions: [
                .init(choice: .confirm, title: String(localized: "Clear History", comment: "Confirm clearing unpinned history"), destructive: true),
                .init(choice: .cancel, title: String(localized: "Cancel", comment: "Cancel clearing history"))
            ]
        ) == .confirm
    }
    @objc private func grantAccessibility() { PasteEngine.prompt() }
    @objc private func showHistoryFailure() { showFailure() }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            switch service.status {
            case .enabled: try service.unregister()
            case .requiresApproval: SMAppService.openSystemSettingsLoginItems(); return
            default: try service.register()
            }
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch {
            NSSound.beep()
            Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "login").error("login error=\((error as NSError).code, privacy: .public)")
        }
    }

    private static func glyph(opacity: CGFloat, tint: NSColor? = nil) -> NSImage? {
        let data = ["clipnoir-menubar-18", "clipnoir-menubar-18@2x"].compactMap { name -> Data? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return try? Data(contentsOf: url)
        }
        if data.count == 2, let image = glyph(imageData: data, opacity: opacity, tint: tint) { return image }
        let fallback = NSImage(systemSymbolName: "clipboard", accessibilityDescription: nil)
        if let tint, let fallback {
            let colored = fallback.withSymbolConfiguration(.init(paletteColors: [tint]))
            colored?.isTemplate = false
            return colored
        }
        guard opacity != 1, let fallback else { fallback?.isTemplate = true; return fallback }
        let dimmed = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            fallback.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        dimmed.isTemplate = true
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
