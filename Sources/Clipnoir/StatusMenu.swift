import AppKit
import ClipnoirCore
import ServiceManagement
import OSLog

@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()
    private let model: HistoryModel
    private let alerts: HistoryAlertPresenter
    private let watcher: PasteboardWatcher?
    private let openPanel: () -> Void
    private let showFailure: () -> Void
    private var pause: NSMenuItem!
    private var ignore: NSMenuItem!
    private var clear: NSMenuItem!
    private var clearing = false
    private var grant: NSMenuItem!
    private var login: NSMenuItem!
    private var failure: NSMenuItem!
    private let normalImage = StatusMenu.glyph(opacity: 1)
    private lazy var pausedImage = StatusMenu.glyph(opacity: 0.4)

    init(model: HistoryModel, alerts: HistoryAlertPresenter, watcher: PasteboardWatcher?,
         openPanel: @escaping () -> Void, showFailure: @escaping () -> Void) {
        self.alerts = alerts
        self.model = model; self.watcher = watcher; self.openPanel = openPanel; self.showFailure = showFailure
        super.init()
        menu.delegate = self; menu.autoenablesItems = false
        let open = add(String(localized: "Open Clipnoir", comment: "Open history menu item"), #selector(open), key: "v")
        open.keyEquivalentModifierMask = [.option, .shift, .command]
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
        item.button?.target = self; item.button?.action = #selector(clicked)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        watcher?.onChange = { [weak self] in self?.updateIcon() }
        updateIcon()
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

    private func updateIcon() {
        let state = MenuBarState.resolve(shareMode: false, paused: watcher?.state.paused == true)
        item.button?.image = state == .paused ? pausedImage : normalImage
        item.button?.setAccessibilityLabel(state == .paused
            ? String(localized: "Clipnoir, capture paused", comment: "Paused status item accessibility label")
            : String(localized: "Clipnoir", comment: "Status item accessibility label"))
    }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        let flags = event?.modifierFlags.intersection([.option, .shift, .command, .control]) ?? []
        if event?.type != .rightMouseUp && !flags.contains(.control) {
            if flags == [.option, .shift] { ignoreNext(); return }
            if flags == [.option] { togglePause(); return }
        }
        // Temporarily attach the menu so AppKit owns highlighting and menu tracking.
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }
    @objc private func open() { openPanel() }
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

    private static func glyph(opacity: CGFloat) -> NSImage? {
        let data = ["clipnoir-menubar-18", "clipnoir-menubar-18@2x"].compactMap { name -> Data? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return try? Data(contentsOf: url)
        }
        if data.count == 2, let image = glyph(imageData: data, opacity: opacity) { return image }
        let fallback = NSImage(systemSymbolName: "clipboard", accessibilityDescription: nil)
        guard opacity != 1, let fallback else { fallback?.isTemplate = true; return fallback }
        let dimmed = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            fallback.draw(in: rect, from: .zero, operation: .sourceOver, fraction: opacity)
            return true
        }
        dimmed.isTemplate = true
        return dimmed
    }

    /// Accept source data separately so both optical cuts can be tested without a bundle.
    static func glyph(imageData: [Data], opacity: CGFloat) -> NSImage? {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size)
        for data in imageData {
            guard let source = NSBitmapImageRep(data: data) else { return nil }
            let rep: NSBitmapImageRep
            if opacity == 1 {
                rep = source
            } else {
                // Render into a known RGBA space. Per-pixel NSColor conversion is
                // unsupported for the kit PNGs' calibrated color space and logs errors.
                guard let cgImage = source.cgImage,
                      let context = CGContext(data: nil, width: source.pixelsWide, height: source.pixelsHigh,
                        bitsPerComponent: 8, bytesPerRow: source.pixelsWide * 4,
                        space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return nil }
                context.setAlpha(opacity)
                context.setBlendMode(.copy)
                context.draw(cgImage, in: CGRect(x: 0, y: 0, width: source.pixelsWide, height: source.pixelsHigh))
                guard let rendered = context.makeImage() else { return nil }
                rep = NSBitmapImageRep(cgImage: rendered)
            }
            rep.size = size
            image.addRepresentation(rep)
        }
        image.isTemplate = true
        return image
    }
}
