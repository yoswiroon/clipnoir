import AppKit
import Carbon
import QuartzCore

enum GlobalShortcut: UInt32 {
    case openPanel = 1, fallback, shareMode

    var keyCode: UInt32 { UInt32(self == .fallback ? kVK_ANSI_V : kVK_ANSI_C) }
    var carbonModifiers: UInt32 {
        switch self {
        case .openPanel: UInt32(shiftKey | cmdKey)
        case .fallback: UInt32(optionKey | shiftKey | cmdKey)
        case .shareMode: UInt32(controlKey | shiftKey | cmdKey)
        }
    }
    var display: String {
        switch self {
        case .openPanel: "⇧⌘C"
        case .fallback: "⌥⇧⌘V"
        case .shareMode: "⌃⇧⌘C"
        }
    }

    @MainActor func setKeyEquivalent(on item: NSMenuItem) {
        item.keyEquivalent = self == .fallback ? "v" : "c"
        switch self {
        case .openPanel: item.keyEquivalentModifierMask = [.shift, .command]
        case .fallback: item.keyEquivalentModifierMask = [.option, .shift, .command]
        case .shareMode: item.keyEquivalentModifierMask = [.control, .shift, .command]
        }
    }
}

@MainActor
final class GlobalHotKey {
    private var registrations: [GlobalShortcut: (ref: EventHotKeyRef, action: (CFTimeInterval) -> Void)] = [:]
    private var handler: EventHandlerRef?
    private static let signature: OSType = 0x434C504E

    init() throws(RegistrationError) {
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            let start = CACurrentMediaTime()
            guard let context else { return OSStatus(eventNotHandledErr) }
            // Carbon dispatches application events on the main event loop.
            return MainActor.assumeIsolated {
                let owner = Unmanaged<GlobalHotKey>.fromOpaque(context).takeUnretainedValue()
                var pressed = EventHotKeyID()
                let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                               EventParamType(typeEventHotKeyID), nil,
                                               MemoryLayout<EventHotKeyID>.size, nil, &pressed)
                guard result == noErr, pressed.signature == GlobalHotKey.signature,
                      let shortcut = GlobalShortcut(rawValue: pressed.id),
                      let registration = owner.registrations[shortcut] else { return OSStatus(eventNotHandledErr) }
                registration.action(start)
                return noErr
            }
        }, 1, &event, context, &handler)
        guard installed == noErr else { throw RegistrationError.status(installed) }
    }

    func register(_ shortcut: GlobalShortcut, action: @escaping (CFTimeInterval) -> Void) throws(RegistrationError) {
        let id = EventHotKeyID(signature: Self.signature, id: shortcut.rawValue)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(shortcut.keyCode, shortcut.carbonModifiers, id,
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else { throw RegistrationError.status(status) }
        registrations[shortcut] = (ref, action)
    }

    func invalidate() {
        for registration in registrations.values { UnregisterEventHotKey(registration.ref) }
        registrations.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
    }

    enum RegistrationError: Error {
        case status(OSStatus)
        var code: OSStatus { switch self { case .status(let code): code } }
    }
}
