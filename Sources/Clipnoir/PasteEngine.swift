import AppKit
import ClipnoirCore
@preconcurrency import ApplicationServices
import Carbon
import OSLog
import QuartzCore

@MainActor
enum PasteEngine {
    private struct Snapshot {
        let items: [[Representation]]
        let clearAt: ContinuousClock.Instant?
    }
    private enum Cleanup {
        case restore(Snapshot)
        case clear(at: ContinuousClock.Instant)
    }
    private static var pending: (changeCount: Int, action: Cleanup)?
    private static var cleanupTask: Task<Void, Never>?

    static var trusted: Bool { AXIsProcessTrusted() }
    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    static func prompt() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }
    @discardableResult static func copy(_ text: String) -> Bool {
        cancelCleanup()
        let board = NSPasteboard.general
        board.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        item.setData(Data(), forType: .init(CaptureMarkers.origin))
        return board.writeObjects([item])
    }
    static func use(_ plan: PastePlan, autoPaste: Bool, start: CFTimeInterval, closePanel: () -> Void) -> Bool {
        let board = NSPasteboard.general
        let replacing = board.changeCount
        let previous: Snapshot?
        if plan.isSecret, autoPaste {
            guard let saved = snapshot(board, changeCount: replacing) else { return false }
            previous = saved
        } else {
            previous = nil
        }
        guard let changeCount = write(plan.items, to: board,
                                      replacing: previous == nil ? nil : replacing,
                                      onFailure: previous) else {
            if let pending, pending.changeCount != board.changeCount { cancelCleanup() }
            return false
        }
        cancelCleanup()
        closePanel()
        let posted = autoPaste && post(start: start).posted
        if plan.isSecret {
            if posted, let previous {
                schedule(.restore(previous), changeCount: changeCount, at: .now + .milliseconds(500))
            } else {
                let deadline = ContinuousClock.now + .seconds(60)
                schedule(.clear(at: deadline), changeCount: changeCount, at: deadline)
            }
        }
        return true
    }
    private static func write(_ representations: [[Representation]], to board: NSPasteboard,
                              replacing expected: Int? = nil, onFailure previous: Snapshot? = nil) -> Int? {
        var items: [NSPasteboardItem] = []
        for representations in representations {
            let item = NSPasteboardItem()
            for rep in representations {
                guard item.setData(rep.data, forType: .init(rep.type)) else { return nil }
            }
            items.append(item)
        }
        if let expected, board.changeCount != expected { return nil }
        let cleared = board.clearContents()
        if items.isEmpty { return cleared }
        if board.writeObjects(items) { return board.changeCount }
        if let previous { restore(previous, to: board, replacing: cleared) }
        return nil
    }
    private static func snapshot(_ board: NSPasteboard, changeCount: Int) -> Snapshot? {
        var clearAt: ContinuousClock.Instant?
        if let pending, pending.changeCount == changeCount {
            switch pending.action {
            case .restore(let previous):
                // A second auto-paste should restore the original clipboard, not the first temporary secret.
                return previous
            case .clear(let deadline): clearAt = deadline
            }
        }
        guard let pasteboardItems = board.pasteboardItems else { return nil }
        var items: [[Representation]] = []
        for item in pasteboardItems {
            var representations: [Representation] = []
            for type in item.types {
                guard let data = item.data(forType: type) else { return nil }
                representations.append(Representation(type: type.rawValue, data: data))
            }
            items.append(representations)
        }
        guard board.changeCount == changeCount else { return nil }
        return Snapshot(items: items, clearAt: clearAt)
    }
    private static func restore(_ snapshot: Snapshot, to board: NSPasteboard, replacing changeCount: Int) {
        var items = snapshot.items
        if !items.isEmpty, items[0].allSatisfy({ $0.type != CaptureMarkers.origin }) {
            items[0].append(Representation(type: CaptureMarkers.origin, data: Data()))
        }
        // A copy-only secret keeps its original lifetime even if briefly replaced by an auto-paste.
        if let deadline = snapshot.clearAt, deadline <= .now {
            if board.changeCount == changeCount { board.clearContents() }
        } else if let restored = write(items, to: board, replacing: changeCount), let deadline = snapshot.clearAt {
            schedule(.clear(at: deadline), changeCount: restored, at: deadline)
        }
    }
    private static func cancelCleanup() {
        cleanupTask?.cancel()
        cleanupTask = nil
        pending = nil
    }
    private static func schedule(_ action: Cleanup, changeCount: Int, at deadline: ContinuousClock.Instant) {
        cancelCleanup()
        pending = (changeCount, action)
        cleanupTask = Task {
            do { try await ContinuousClock().sleep(until: deadline) }
            catch { return }
            guard !Task.isCancelled, let pending else { return }
            cancelCleanup()
            let board = NSPasteboard.general
            guard board.changeCount == pending.changeCount else { return }
            switch pending.action {
            case .restore(let previous): restore(previous, to: board, replacing: pending.changeCount)
            case .clear: board.clearContents()
            }
        }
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
