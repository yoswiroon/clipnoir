import AppKit
import Carbon
import ClipnoirCore
import Observation
import SwiftUI

@MainActor @Observable
final class FirstRunSession {
    var flow: FirstRunFlow
    let shortcuts: ShortcutSettings
    var layoutRevision = 0

    init(step: FirstRunFlow.Step, shortcuts: ShortcutSettings) {
        flow = FirstRunFlow(step: step)
        self.shortcuts = shortcuts
    }
}

@MainActor
final class FirstRunWindowController: NSObject, NSWindowDelegate {
    enum Action { case back, skip, advance }

    let window: NSWindow
    private let session: FirstRunSession
    private let fixtureMode: Bool
    private let simulatedTrust: Bool?
    private let onClose: () -> Void
    private let showLoginNote: (String) -> Void
    private var permissionTask: Task<Void, Never>?
    private var activationObserver: NSObjectProtocol?
    private var keyboardObserver: NSObjectProtocol?
    private static let settingsBundleID = "com.apple.systempreferences"
    private static let size = NSSize(width: 504, height: 528)

    init(defaults: UserDefaults, shortcuts: ShortcutSettings, fixtureMode: Bool,
         fixture: FirstRunFixture?, forceUntrusted: Bool,
         onClose: @escaping () -> Void, showLoginNote: @escaping (String) -> Void) {
        self.fixtureMode = fixtureMode
        simulatedTrust = fixture?.simulatedTrust ?? (forceUntrusted ? false : nil)
        self.onClose = onClose
        self.showLoginNote = showLoginNote
        session = FirstRunSession(step: fixture?.step ?? .welcome, shortcuts: shortcuts)
        let panel = FirstRunPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                                  styleMask: [.titled, .closable, .miniaturizable, .nonactivatingPanel, .fullSizeContentView],
                                  backing: .buffered, defer: false)
        window = panel
        super.init()
        window.delegate = self
        window.title = L10n.text("Clipnoir", comment: "First-run window title")
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.setFrame(NSRect(origin: .zero, size: Self.size), display: false)
        window.isReleasedWhenClosed = false
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.isFloatingPanel = false
        panel.onReturn = { [weak self] in self?.perform(.advance) }
        panel.isRecordingShortcut = { shortcuts.recording != nil }
        let host = NSHostingView(rootView: FirstRunView(session: session, windowTitle: window.title, icon: NSApp.applicationIconImage,
            glyph: StatusMenu.glyph(opacity: 1), action: { [weak self] in self?.perform($0) }))
        host.sizingOptions = []
        // Place the title bar in AppKit's chrome area alongside the native window buttons.
        host.safeAreaRegions = []
        window.contentView = host
        SettingsDefaults.applyCaptureProtection(defaults, to: window)
    }

    func present() {
        let mouse = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(mouse) }) ?? NSScreen.main {
            let frame = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: round(frame.midX - window.frame.width / 2),
                                          y: round(frame.midY - window.frame.height / 2)))
        } else {
            window.center()
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        if !window.isKeyWindow || !window.isVisible {
            window.level = .floating
            window.orderFrontRegardless()
            window.makeKeyAndOrderFront(nil)
        }
        let keyboardChanged = Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String)
        keyboardObserver = DistributedNotificationCenter.default().addObserver(forName: keyboardChanged, object: nil, queue: .main) {
            [weak self] _ in MainActor.assumeIsolated { self?.session.layoutRevision &+= 1 }
        }
        updatePolling()
    }

    func panelOpenedFromHotkey() {
        guard window.isVisible, !window.isMiniaturized else { return }
        let before = session.flow.step
        session.flow.panelOpened()
        if session.flow.step != before { announce(FirstRunCopy.noticed) }
    }

    private var trusted: Bool { simulatedTrust ?? PasteEngine.trusted }

    private func perform(_ action: Action) {
        switch action {
        case .back:
            session.flow.back(trusted: trusted)
        case .skip:
            session.flow.skipPermission()
        case .advance:
            switch session.flow.step {
            case .welcome, .accessibility(.granted):
                session.flow.continueForward(trusted: trusted)
            case .accessibility:
                checkPermission()
                if session.flow.step != .accessibility(.granted) {
                    session.flow.openedSystemSettings()
                    PasteEngine.openAccessibilitySettings()
                    recordSettingsVisit()
                }
            case .ready:
                finish()
                return
            }
        }
        updatePolling()
    }

    private func finish() {
        guard let intent = session.flow.finish() else { return }
        var note: String?
        if !fixtureMode {
            do {
                if try LoginItem.setEnabled(intent) == .requiresApproval { note = LoginItem.approvalNote }
            } catch {
                note = LoginItem.failureNote
            }
        }
        window.close()
        if let note { showLoginNote(note) }
    }

    private func updatePolling() {
        guard case .accessibility = session.flow.step, window.isVisible, !window.isMiniaturized else {
            stopPolling()
            return
        }
        guard permissionTask == nil else { return }
        activationObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let bundleID = (notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            MainActor.assumeIsolated {
                if bundleID == Self.settingsBundleID {
                    self?.session.flow.visitedSystemSettings()
                }
            }
        }
        checkPermission()
        permissionTask = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(1)) }
                catch { return }
                self?.checkPermission()
            }
        }
    }

    private func stopPolling() {
        permissionTask?.cancel()
        permissionTask = nil
        if let activationObserver { NSWorkspace.shared.notificationCenter.removeObserver(activationObserver) }
        activationObserver = nil
    }

    private func recordSettingsVisit() {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == Self.settingsBundleID {
            session.flow.visitedSystemSettings()
        }
    }

    private func checkPermission() {
        guard case .accessibility = session.flow.step, window.isVisible, !window.isMiniaturized else { return }
        recordSettingsVisit()
        let before = session.flow.step
        session.flow.checkPermission(trusted: trusted, now: .now)
        if session.flow.step == .accessibility(.granted), before != session.flow.step {
            announce(FirstRunCopy.granted)
        }
    }

    private func announce(_ message: String) {
        AccessibilityAnnouncement.post(message, in: window)
    }

    func windowDidBecomeKey(_ notification: Notification) {
        recordSettingsVisit()
        session.flow.returnedToWindow(at: .now)
        checkPermission()
    }

    func windowDidResignKey(_ notification: Notification) {
        window.level = .normal
        session.flow.leftWindow()
    }

    func windowDidMiniaturize(_ notification: Notification) { stopPolling() }
    func windowDidDeminiaturize(_ notification: Notification) { updatePolling() }

    func windowWillClose(_ notification: Notification) {
        stopPolling()
        if let keyboardObserver { DistributedNotificationCenter.default().removeObserver(keyboardObserver) }
        keyboardObserver = nil
        onClose()
    }
}

@MainActor
private final class FirstRunPanel: NSPanel, WindowShortcutHandling {
    var onReturn: (() -> Void)?
    var isRecordingShortcut: (() -> Bool)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { NSApp.isActive }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, handleWindowShortcut(ShortcutBinding(event), isRepeat: event.isARepeat) { return }
        if event.type == .keyDown, ShortcutModifiers(event.modifierFlags).isEmpty,
           [kVK_Return, kVK_ANSI_KeypadEnter].contains(Int(event.keyCode)) {
            if !event.isARepeat { onReturn?() }
            return
        }
        super.sendEvent(event)
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.type == .keyDown, handleWindowShortcut(ShortcutBinding(event), isRepeat: event.isARepeat) { return true }
        return super.performKeyEquivalent(with: event)
    }

    func handleWindowShortcut(_ binding: ShortcutBinding, isRepeat: Bool) -> Bool {
        guard binding.keyCode == UInt16(kVK_ANSI_W), binding.modifiers == .command,
              isRecordingShortcut?() != true else { return false }
        if !isRepeat { performClose(nil) }
        return true
    }

    override func cancelOperation(_ sender: Any?) {}
}
