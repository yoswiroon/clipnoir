import AppKit
import ClipnoirCore

@MainActor
final class HistoryFailureAlert {
    private let model: HistoryModel
    private var presenting = false
    init(model: HistoryModel) { self.model = model }

    func show() {
        guard !presenting, model.failure != nil else { return }
        presenting = true
        Task {
            defer { presenting = false }
            while let failure = model.failure {
                NSApp.activate(ignoringOtherApps: true)
                let alert = makeAlert(failure)
                let response = alert.runModal()
                if failure.offersReset {
                    switch response {
                    case .alertSecondButtonReturn:
                        guard confirmReset() else { return }
                        await model.resetAndReload()
                    case .alertThirdButtonReturn: NSApp.terminate(nil); return
                    default: return
                    }
                } else {
                    guard response == .alertFirstButtonReturn else { return }
                    await model.retry()
                }
            }
        }
    }

    private func makeAlert(_ failure: HistoryFailure) -> NSAlert {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.window.sharingType = .none
        switch failure {
        case .keyLost, .keyWrong:
            alert.messageText = String(localized: "Clipnoir can’t unlock your history", comment: "History key failure alert title")
        case .newerVersion, .unreadable:
            alert.messageText = String(localized: "Clipnoir can’t open your history", comment: "History read failure alert title")
        }
        switch failure {
        case .keyLost:
            alert.informativeText = String(localized: "The key for your saved history isn’t in your keychain. This can happen after restoring from a backup or moving to another Mac. Without it, the saved history can’t be read.", comment: "Missing history key explanation")
        case .keyWrong:
            alert.informativeText = String(localized: "The key in your keychain doesn’t open your saved history, so it can’t be read.", comment: "Wrong history key explanation")
        case .newerVersion:
            alert.informativeText = String(localized: "Your history was saved by a newer version of Clipnoir. Update Clipnoir to open it.", comment: "Newer history schema explanation")
        case .unreadable:
            alert.informativeText = String(localized: "Something went wrong while reading the history file.", comment: "Unreadable history explanation")
        }
        if failure.offersReset {
            alert.addButton(withTitle: String(localized: "Not Now", comment: "Dismiss history failure"))
            alert.addButton(withTitle: String(localized: "Reset History…", comment: "Request history reset confirmation"))
            alert.addButton(withTitle: String(localized: "Quit Clipnoir", comment: "Quit from history failure alert"))
        } else {
            alert.addButton(withTitle: String(localized: "Try Again", comment: "Retry reading history"))
            alert.addButton(withTitle: String(localized: "Not Now", comment: "Dismiss history failure"))
        }
        alert.buttons[0].keyEquivalent = "\r"
        return alert
    }

    private func confirmReset() -> Bool {
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.window.sharingType = .none
        alert.messageText = String(localized: "Reset history?", comment: "Confirm irreversible history reset")
        alert.informativeText = String(localized: "All saved history will be deleted and a new key will be created. This can’t be undone.", comment: "History reset consequences")
        let reset = alert.addButton(withTitle: String(localized: "Reset History", comment: "Confirm history reset button"))
        reset.hasDestructiveAction = true
        reset.keyEquivalent = ""
        let cancel = alert.addButton(withTitle: String(localized: "Cancel", comment: "Cancel history reset"))
        cancel.keyEquivalent = "\r"
        alert.window.defaultButtonCell = cancel.cell as? NSButtonCell
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal() == .alertFirstButtonReturn
    }
}
