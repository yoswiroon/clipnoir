import AppKit
import Carbon
import ClipnoirCore
import QuartzCore

extension ShortcutModifiers {
    init(_ flags: NSEvent.ModifierFlags) {
        self.init()
        if flags.contains(.command) { insert(.command) }
        if flags.contains(.shift) { insert(.shift) }
        if flags.contains(.option) { insert(.option) }
        if flags.contains(.control) { insert(.control) }
    }
    var eventFlags: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if contains(.command) { flags.insert(.command) }
        if contains(.shift) { flags.insert(.shift) }
        if contains(.option) { flags.insert(.option) }
        if contains(.control) { flags.insert(.control) }
        return flags
    }
}

extension ShortcutBinding {
    init(_ event: NSEvent) {
        self.init(keyCode: event.keyCode, modifiers: ShortcutModifiers(event.modifierFlags))
    }

    @MainActor var keycaps: [String] { modifiers.glyphs + [displayKeyGlyph] }
    @MainActor var display: String { keycaps.joined() }

    @MainActor private var displayKeyGlyph: String {
        keyGlyph(in: TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue())
    }

    @MainActor func keyGlyph(in source: TISInputSource?) -> String {
        keyGlyph(layoutGlyph: translatedKey(in: source))
    }

    @MainActor private func translatedKey(in source: TISInputSource?) -> String? {
        guard let source,
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue()
        guard CFDataGetLength(data) > 0, let bytes = CFDataGetBytePtr(data) else { return nil }
        var deadKeyState: UInt32 = 0
        var length = 0
        var characters = [UniChar](repeating: 0, count: 8)
        let status = withExtendedLifetime(source) {
            bytes.withMemoryRebound(to: UCKeyboardLayout.self, capacity: 1) { layout in
                UCKeyTranslate(layout, keyCode, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                               OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeyState, characters.count, &length, &characters)
            }
        }
        guard status == noErr, length > 0 else { return nil }
        let value = String(decoding: characters.prefix(length), as: UTF16.self)
        return value.unicodeScalars.allSatisfy { !CharacterSet.controlCharacters.contains($0) } ? value : nil
    }

    @MainActor func setKeyEquivalent(on item: NSMenuItem) {
        let glyph = displayKeyGlyph
        item.keyEquivalent = switch keyCode {
        case UInt16(kVK_Space): " "
        case UInt16(kVK_Return): "\r"
        case UInt16(kVK_Tab): "\t"
        case UInt16(kVK_Escape): "\u{1B}"
        case UInt16(kVK_Delete): "\u{8}"
        case UInt16(kVK_ForwardDelete): "\u{F728}"
        case UInt16(kVK_Home): "\u{F729}"
        case UInt16(kVK_End): "\u{F72B}"
        case UInt16(kVK_PageUp): "\u{F72C}"
        case UInt16(kVK_PageDown): "\u{F72D}"
        case UInt16(kVK_LeftArrow): "\u{F702}"
        case UInt16(kVK_RightArrow): "\u{F703}"
        case UInt16(kVK_DownArrow): "\u{F701}"
        case UInt16(kVK_UpArrow): "\u{F700}"
        default:
            if glyph.hasPrefix("F"), let number = Int(glyph.dropFirst()), let scalar = UnicodeScalar(0xF703 + number) {
                String(scalar)
            } else { glyph.count == 1 ? glyph.lowercased() : "" }
        }
        item.keyEquivalentModifierMask = modifiers.eventFlags
    }
}

@MainActor
protocol WindowShortcutHandling {
    func handleWindowShortcut(_ binding: ShortcutBinding, isRepeat: Bool) -> Bool
}

@MainActor
final class GlobalHotKey {
    private var registrations: [ShortcutAction: (id: UInt32, ref: EventHotKeyRef, action: (CFTimeInterval) -> Void)] = [:]
    private var nextID: UInt32 = 0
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
                      let registration = owner.registrations.values.first(where: { $0.id == pressed.id }) else {
                    return OSStatus(eventNotHandledErr)
                }
                registration.action(start)
                return noErr
            }
        }, 1, &event, context, &handler)
        guard installed == noErr else { throw RegistrationError.status(installed) }
    }

    func register(_ binding: ShortcutBinding, for shortcut: ShortcutAction,
                  action: @escaping (CFTimeInterval) -> Void) throws(RegistrationError) {
        nextID &+= 1
        let id = EventHotKeyID(signature: Self.signature, id: nextID)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(binding.keyCode), binding.modifiers.rawValue, id,
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &ref)
        guard status == noErr, let ref else { throw RegistrationError.status(status) }
        unregister(shortcut)
        registrations[shortcut] = (id.id, ref, action)
    }

    func unregister(_ shortcut: ShortcutAction) {
        if let registration = registrations.removeValue(forKey: shortcut) { UnregisterEventHotKey(registration.ref) }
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
