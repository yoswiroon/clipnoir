import AppKit
import Carbon
import ClipnoirCore
import Observation
import OSLog

extension ShortcutAction {
    var title: String {
        switch self {
        case .openPanel: String(localized: "Open Clipnoir", comment: "Shortcut to open the history panel")
        case .shareMode: String(localized: "Share mode", comment: "Shortcut to toggle share mode")
        case .pauseCapture: String(localized: "Pause / resume capture", comment: "Shortcut to pause and resume capture")
        case .ignoreNext: String(localized: "Ignore next copy", comment: "Shortcut to skip the next clipboard change")
        }
    }
}

enum ShortcutOverride: Codable, Equatable {
    case custom(ShortcutBinding), cleared
}

@MainActor
protocol ShortcutRegistrar {
    func register(_ binding: ShortcutBinding, for shortcut: ShortcutAction,
                  action: @escaping (CFTimeInterval) -> Void) throws(GlobalHotKey.RegistrationError)
    func unregister(_ shortcut: ShortcutAction)
    func invalidate()
}

extension GlobalHotKey: ShortcutRegistrar {}

@MainActor @Observable
final class ShortcutSettings {
    private enum Warning {
        case conflict(ShortcutBinding, owner: String)
        case registrationFailed

        @MainActor var message: String {
            switch self {
            case .conflict(let binding, let owner):
                String(localized: "\(binding.display) is used by \(owner). Shortcut not changed.", comment: "Shortcut conflict; includes combination and owner")
            case .registrationFailed:
                String(localized: "Couldn’t register this shortcut. Shortcut not changed.", comment: "Shortcut registration error")
            }
        }
    }

    private let defaults: UserDefaults
    private let makeHotKeys: () throws(GlobalHotKey.RegistrationError) -> any ShortcutRegistrar
    private let systemShortcuts: () -> [ShortcutBinding: Int]
    private var overrides: [ShortcutAction: ShortcutOverride]
    private(set) var active: [ShortcutAction: ShortcutBinding] = [:]
    private var launchWarnings: [ShortcutAction: Warning] = [:]
    private var recorderWarnings: [ShortcutAction: Warning] = [:]
    private(set) var recording: ShortcutAction?
    @ObservationIgnored private var frames: [ShortcutAction: CGRect] = [:]
    var recordingFrame: CGRect { recording.flatMap { frames[$0] } ?? .null }
    @ObservationIgnored var changed: (() -> Void)?
    @ObservationIgnored var perform: ((ShortcutAction, CFTimeInterval) -> Void)?
    private var hotKeys: (any ShortcutRegistrar)?
    private let logger = Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "shortcuts")

    init(defaults: UserDefaults,
         makeHotKeys: @escaping () throws(GlobalHotKey.RegistrationError) -> any ShortcutRegistrar = { try GlobalHotKey() },
         systemShortcuts: @escaping () -> [ShortcutBinding: Int] = { ShortcutSettings.symbolicShortcuts() }) {
        self.defaults = defaults
        self.makeHotKeys = makeHotKeys
        self.systemShortcuts = systemShortcuts
        overrides = defaults.data(forKey: "globalShortcuts").flatMap {
            try? JSONDecoder().decode([ShortcutAction: ShortcutOverride].self, from: $0)
        } ?? [:]
    }

    func saved(_ action: ShortcutAction) -> ShortcutBinding? {
        switch overrides[action] {
        case .custom(let binding): binding.isRecordable ? binding : nil
        case .cleared: nil
        case nil: action.defaultBinding
        }
    }

    func warning(for action: ShortcutAction) -> String? {
        (recorderWarnings[action] ?? launchWarnings[action])?.message
    }

    func unavailableLabel(for action: ShortcutAction) -> String? {
        guard let binding = saved(action), active[action] != binding else { return nil }
        if case .conflict(_, let owner) = launchWarnings[action] {
            return String(localized: "\(binding.display), used by \(owner)", comment: "Accessibility label for an unavailable saved shortcut with a known conflict")
        }
        return String(localized: "\(binding.display), unavailable", comment: "Accessibility label for an unregistered saved shortcut")
    }

    func install() {
        guard hotKeys == nil else { return }
        do { hotKeys = try makeHotKeys() }
        catch { logger.error("Hotkey handler status=\(error.code, privacy: .public)") }
        let system = systemShortcuts()
        for action in ShortcutAction.allCases {
            guard let binding = saved(action) else { continue }
            if let rejection = attempt(binding, for: action, system: system) {
                if action == .openPanel, overrides[action] == nil,
                   attempt(.launchFallback, for: action, system: system) == nil { continue }
                launchWarnings[action] = rejection
            }
        }
    }

    func stop() { hotKeys?.invalidate(); hotKeys = nil }

    func beginRecording(_ action: ShortcutAction) {
        recorderWarnings.removeAll()
        recording = action
    }
    func cancelRecording() { recording = nil }
    func setFrame(_ frame: CGRect, for action: ShortcutAction) { frames[action] = frame }

    @discardableResult
    func record(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown else { return false }
        if event.isARepeat { return recording != nil }
        return record(keyCode: event.keyCode, modifiers: ShortcutModifiers(event.modifierFlags))
    }

    func record(keyCode: UInt16, modifiers: ShortcutModifiers) -> Bool {
        guard let action = recording else { return false }
        switch (modifiers, Int(keyCode)) {
        case ([], kVK_Escape): cancelRecording(); return true
        case ([], kVK_Tab), (.shift, kVK_Tab): cancelRecording(); return false
        case ([], kVK_Delete), ([], kVK_ForwardDelete): save(nil, for: action); return true
        default: break
        }
        let binding = ShortcutBinding(keyCode: keyCode, modifiers: modifiers)
        if binding.isRecordable { save(binding, for: action) }
        return true
    }

    private func save(_ binding: ShortcutBinding?, for action: ShortcutAction) {
        cancelRecording()
        if let binding {
            if let rejection = attempt(binding, for: action, system: systemShortcuts()) {
                recorderWarnings[action] = rejection
                return
            }
            overrides[action] = .custom(binding)
        } else {
            hotKeys?.unregister(action)
            active.removeValue(forKey: action)
            overrides[action] = .cleared
        }
        recorderWarnings.removeAll()
        launchWarnings.removeValue(forKey: action)
        if let data = try? JSONEncoder().encode(overrides) { defaults.set(data, forKey: "globalShortcuts") }
        changed?()
    }

    private func attempt(_ binding: ShortcutBinding, for action: ShortcutAction,
                         system: [ShortcutBinding: Int]) -> Warning? {
        let savedBindings = Dictionary(uniqueKeysWithValues: ShortcutAction.allCases.compactMap { action in
            saved(action).map { (action, $0) }
        })
        if let owner = binding.owner(in: savedBindings, excluding: action) ?? binding.owner(in: active, excluding: action) {
            let name = String(localized: "Clipnoir’s \(owner.title)", comment: "Name of a conflicting Clipnoir shortcut")
            return .conflict(binding, owner: name)
        }
        if binding == ShortcutBinding(keyCode: UInt16(kVK_ANSI_Comma), modifiers: .command) {
            return .conflict(binding, owner: String(localized: "Clipnoir’s Settings", comment: "The fixed panel Settings shortcut"))
        }
        if let id = system[binding] { return .conflict(binding, owner: Self.symbolicOwner(id)) }
        if active[action] == binding { return nil }
        guard let hotKeys else { return .registrationFailed }
        do {
            try hotKeys.register(binding, for: action) { [weak self] start in
                guard let self else { return }
                if let recording { save(binding, for: recording) }
                else { perform?(action, start) }
            }
            active[action] = binding
            return nil
        } catch {
            if error.code == OSStatus(eventHotKeyExistsErr) {
                return .conflict(binding, owner: Self.otherOwner)
            }
            logger.error("Hotkey registration status=\(error.code, privacy: .public)")
            return .registrationFailed
        }
    }

    private static var otherOwner: String {
        String(localized: "another app", comment: "Unknown owner of a taken shortcut")
    }

    private static func symbolicShortcuts() -> [ShortcutBinding: Int] {
        let domain = "com.apple.symbolichotkeys" as CFString
        _ = CFPreferencesSynchronize(domain, kCFPreferencesCurrentUser, kCFPreferencesAnyHost)
        let preferences = CFPreferencesCopyAppValue("AppleSymbolicHotKeys" as CFString, domain) as? [String: Any] ?? [:]
        var shortcuts = SymbolicHotKeys.enabled(in: ["AppleSymbolicHotKeys": preferences])
        let space = UInt16(kVK_Space)
        for (id, modifiers): (Int, ShortcutModifiers) in [(64, [.command]), (65, [.command, .option])] {
            let binding = ShortcutBinding(keyCode: space, modifiers: modifiers)
            if preferences[String(id)] == nil, shortcuts[binding] == nil { shortcuts[binding] = id }
        }
        return shortcuts
    }

    private static func symbolicOwner(_ id: Int) -> String {
        switch id {
        case 64, 65: String(localized: "Spotlight", comment: "System shortcut owner")
        case 28...31, 184: String(localized: "Screenshot", comment: "System shortcut owner")
        case 32...34, 36, 37, 79...82, 118...129: String(localized: "Mission Control", comment: "System shortcut owner")
        case 60, 61: String(localized: "Input Sources", comment: "System shortcut owner")
        case 70: String(localized: "Dictation", comment: "System shortcut owner")
        default: otherOwner
        }
    }
}
