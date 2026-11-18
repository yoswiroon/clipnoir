import AppKit
import ClipnoirCore
@preconcurrency import ApplicationServices
import Carbon
import OSLog
import QuartzCore

@MainActor
enum PasteEngine {
    static var trusted: Bool { AXIsProcessTrusted() }
    static func prompt() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
    @discardableResult static func copy(_ text: String) -> Bool {
        let board = NSPasteboard.general
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: NSPasteboard.PasteboardType("io.github.yoswiroon.clipnoir.origin"))
        return board.writeObjects([item])
    }
    static func write(_ plan: PastePlan) -> Bool {
        let items = plan.items.map { representations in
            let item = NSPasteboardItem()
            for rep in representations { item.setData(rep.data, forType: .init(rep.type)) }
            return item
        }
        NSPasteboard.general.clearContents()
        return NSPasteboard.general.writeObjects(items)
    }
    static func post(start: CFTimeInterval) -> (secure: Bool, posted: Bool) {
        // M0 verified immediate posting after orderOut, including Secure Event Input.
        let secure = IsSecureEventInputEnabled()
        var posted = false
        if trusted,
           let down = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: true),
           let up = CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_ANSI_V), keyDown: false) {
            down.flags = .maskCommand
            up.flags = .maskCommand
            down.post(tap: .cghidEventTap)
            up.post(tap: .cghidEventTap)
            posted = true
        }
        let latency = (CACurrentMediaTime() - start) * 1000
        Logger(subsystem: "io.github.yoswiroon.clipnoir", category: "paste").info("secure_input=\(secure, privacy: .public) enter_to_post_ms=\(latency, privacy: .public)")
        return (secure, posted)
    }
}
