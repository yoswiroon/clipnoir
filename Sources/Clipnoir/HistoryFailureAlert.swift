import AppKit
import ClipnoirCore

@MainActor
final class HistoryFailureAlert {
    private let model: HistoryModel
    private let alerts: HistoryAlertPresenter
    private var presenting = false
    init(model: HistoryModel, alerts: HistoryAlertPresenter) {
        self.model = model
        self.alerts = alerts
    }

    func show() {
        guard !presenting, model.failure != nil else { return }
        presenting = true
        Task {
            defer { presenting = false }
            while let failure = model.failure {
                switch await showAlert(for: failure) {
                case .reset:
                    guard await confirmReset() else { return }
                    await model.resetAndReload()
                case .retry:
                    await model.retry()
                    if failure == .keyUnavailable { return }
                case .quit: NSApp.terminate(nil); return
                case .cancel, .confirm: return
                }
            }
        }
    }

    private func showAlert(for failure: HistoryFailure) async -> HistoryAlertChoice {
        let title = switch failure {
        case .keyLost, .keyWrong:
            String(localized: "Clipnoir can’t unlock your history", comment: "History key failure alert title")
        case .keyUnavailable:
            String(localized: "Clipnoir can’t reach your keychain", comment: "Temporarily unavailable keychain alert title")
        case .newerVersion, .unreadable:
            String(localized: "Clipnoir can’t open your history", comment: "History read failure alert title")
        }
        let message = switch failure {
        case .keyLost:
            String(localized: "The key for your saved history isn’t in your keychain. This can happen after restoring from a backup or moving to another Mac. Without it, the saved history can’t be read.", comment: "Missing history key explanation")
        case .keyWrong:
            String(localized: "The key in your keychain doesn’t open your saved history, so it can’t be read.", comment: "Wrong history key explanation")
        case .keyUnavailable:
            String(localized: "macOS didn’t allow access to the key for your history just now. Clipnoir will try again when your Mac is unlocked.", comment: "Temporarily unavailable keychain explanation")
        case .newerVersion:
            String(localized: "Your history was saved by a newer version of Clipnoir. Update Clipnoir to open it.", comment: "Newer history schema explanation")
        case .unreadable:
            String(localized: "Something went wrong while reading the history file.", comment: "Unreadable history explanation")
        }
        let dismiss = HistoryAlertAction(choice: .cancel, title: String(localized: "Not Now", comment: "Dismiss history failure"))
        if failure.offersReset {
            return await alerts.show(title: title, message: message, actions: [
                .init(choice: .quit, title: String(localized: "Quit Clipnoir", comment: "Quit from history failure alert")),
                .init(choice: .reset, title: String(localized: "Reset History…", comment: "Request history reset confirmation")),
                dismiss
            ])
        }
        return await alerts.show(title: title, message: message, actions: [
            dismiss,
            .init(choice: .retry, title: String(localized: "Try Again", comment: "Retry reading history"))
        ], defaultChoice: .retry)
    }

    private func confirmReset() async -> Bool {
        await alerts.show(
            title: String(localized: "Reset history?", comment: "Confirm irreversible history reset"),
            message: String(localized: "All saved history will be deleted and a new key will be created. This can’t be undone.", comment: "History reset consequences"),
            actions: [
                .init(choice: .confirm, title: String(localized: "Reset History", comment: "Confirm history reset button"), destructive: true),
                .init(choice: .cancel, title: String(localized: "Cancel", comment: "Cancel history reset"))
            ]
        ) == .confirm
    }
}
