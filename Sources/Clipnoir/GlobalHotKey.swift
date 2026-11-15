import Carbon
import QuartzCore

@MainActor
final class GlobalHotKey {
    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let identifier: EventHotKeyID
    private let action: (CFTimeInterval) -> Void

    init(keyCode: UInt32, modifiers: UInt32, action: @escaping (CFTimeInterval) -> Void) throws {
        self.action = action
        self.identifier = EventHotKeyID(signature: 0x434C504E, id: keyCode + 1)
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
                guard result == noErr, pressed.signature == owner.identifier.signature,
                      pressed.id == owner.identifier.id else { return OSStatus(eventNotHandledErr) }
                owner.action(start)
                return noErr
            }
        }, 1, &event, context, &handler)
        guard installed == noErr else { throw RegistrationError.status(installed) }
        let registered = RegisterEventHotKey(keyCode, modifiers, identifier, GetApplicationEventTarget(), 0, &hotKey)
        guard registered == noErr else {
            if let handler { RemoveEventHandler(handler) }
            handler = nil
            throw RegistrationError.status(registered)
        }
    }

    func invalidate() {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        if let handler { RemoveEventHandler(handler) }
        hotKey = nil
        handler = nil
    }

    enum RegistrationError: Error { case status(OSStatus) }
}
