import AppKit

@MainActor
final class UpdateAlert {
    private let defaults: UserDefaults
    private let captureVisible: Bool
    private let target: UpdateInstaller.Target
    private let fixtureDMG: URL?
    private var task: Task<Void, Never>?
    private var downloading = false
    private(set) var window: HistoryAlertPanel?

    init(defaults: UserDefaults, captureVisible: Bool, target: UpdateInstaller.Target, fixtureDMG: URL?) {
        self.defaults = defaults
        self.captureVisible = captureVisible
        self.target = target
        self.fixtureDMG = fixtureDMG
    }

    func show(_ release: UpdateRelease) {
        if let window {
            window.presentUtilityWindow(level: .modalPanel)
            return
        }
        let alert = HistoryAlertPanel(title: title(release),
            message: L10n.text("You have \(target.version). Clipnoir will quit, install the update and open again. Then macOS will ask for your login password once; choose Always Allow.",
                               comment: "Update consent and the Keychain prompt after relaunch"),
            actions: [
                .init(choice: .cancel, title: L10n.text("Not Now", comment: "Dismiss the update offer")),
                .init(choice: .releasePage, title: L10n.text("Release Notes", comment: "Open the release notes in a browser")),
                .init(choice: .confirm, title: L10n.text("Install and Relaunch", comment: "Consent to download and install the update"))
            ], defaultChoice: .confirm, persistent: true)
        window = alert
        SettingsDefaults.applyCaptureProtection(defaults, to: alert, captureVisible: captureVisible)
        alert.onChoice = { [weak self] choice in self?.choose(choice, release: release) }
        NSApp.activate()
        alert.present()
        alert.orderFrontRegardless()
    }

    func finishForTermination() async {
        task?.cancel()
        await task?.value
    }

    private func title(_ release: UpdateRelease) -> String {
        L10n.text("Clipnoir \(release.version) is available", comment: "Update available alert title")
    }

    private func dismiss() {
        window?.onChoice = nil
        window?.orderOut(nil)
        window = nil
        downloading = false
    }

    private func choose(_ choice: HistoryAlertChoice, release: UpdateRelease) {
        switch choice {
        case .cancel:
            if let task { task.cancel() }
            else { dismiss() }
        case .releasePage:
            guard task == nil else { return }
            dismiss()
            NSWorkspace.shared.open(release.page)
        case .confirm: install(release)
        default: break
        }
    }

    private func install(_ release: UpdateRelease) {
        guard task == nil, let window else { return }
        let source: UpdateInstaller.Source = target.relaunchArguments.isEmpty ? .remote(release.download) : .fixture(fixtureDMG)
        task = Task {
            do {
                let swap = try await UpdateInstaller.prepare(release, source: source, target: target,
                    phase: { [weak self] phase in
                        guard !Task.isCancelled else { return }
                        self?.show(phase, release: release)
                    }, progress: { [weak self, weak window] progress in
                        Task { @MainActor [weak self, weak window] in
                            guard let self, let window, self.window === window, downloading else { return }
                            window.updateProgress(min(1, progress.fraction), message: Self.progressMessage(progress))
                        }
                    })
                do {
                    try Task.checkCancellation()
                    try swap.start()
                } catch {
                    swap.discard()
                    throw error
                }
            } catch {
                task = nil
                if Task.isCancelled { dismiss() }
                else {
                    let failure = error as? UpdateInstallError ?? (UpdateInstallError.diskIsFull(error) ? .diskFull : .installFailed)
                    show(failure)
                }
                return
            }
            task = nil
            AppTermination.request()
        }
    }

    private static func progressMessage(_ progress: UpdateDownloadProgress) -> String {
        let received = L10n.current.byteCount(progress.received, style: .file)
        if let total = progress.total {
            let size = L10n.current.byteCount(total, style: .file)
            return L10n.text("Downloading… \(received) of \(size)", comment: "Update bytes received and total")
        }
        return L10n.text("Downloading… \(received)", comment: "Update bytes received when the total is unknown")
    }

    private func show(_ phase: UpdateInstaller.Phase, release: UpdateRelease) {
        guard let window else { return }
        downloading = phase == .downloading
        let message = switch phase {
        case .downloading: L10n.text("Downloading…", comment: "Update download phase")
        case .checking: L10n.text("Checking…", comment: "Update signature and version verification phase")
        case .installing: L10n.text("Installing…", comment: "Update staging and installation phase")
        }
        let actions: [HistoryAlertAction] = downloading ? [.init(choice: .cancel, title: HistoryAlertCopy.cancelButton)] : []
        window.setContent(title: title(release), message: message, actions: actions, defaultChoice: nil,
                          escapeChoice: downloading ? .cancel : nil, progress: downloading ? 0 : nil)
        AccessibilityAnnouncement.post(message, in: window)
    }

    private func show(_ failure: UpdateInstallError) {
        downloading = false
        guard let window else { return }
        let title = L10n.text("Couldn’t install the update", comment: "Update failure alert title")
        let message = switch failure {
        case .notWritable:
            L10n.text("Clipnoir’s folder is read-only or you don’t have permission to change it.", comment: "Update destination is not writable")
        case .translocated:
            L10n.text("macOS is running Clipnoir from a temporary location. Move Clipnoir to Applications and open it there.", comment: "The running app is translocated")
        case .downloadFailed:
            L10n.text("Clipnoir couldn’t download the update.", comment: "Update asset missing or download failed")
        case .invalidImage:
            L10n.text("Clipnoir couldn’t open the update disk image.", comment: "Update disk image could not be mounted")
        case .signatureFailed:
            L10n.text("Clipnoir couldn’t verify that the update came from the same developer.", comment: "The update failed the signature or identity check")
        case .notNewer:
            L10n.text("This update isn’t newer than the version you have.", comment: "Update version is not newer")
        case .diskFull:
            L10n.text("There isn’t enough disk space for the update.", comment: "Update ran out of disk space")
        case .installFailed:
            L10n.text("Clipnoir couldn’t prepare the update. Your current version is still available.", comment: "Update could not be staged or handed off")
        }
        window.setContent(title: title, message: message, actions: [
            .init(choice: .releasePage, title: L10n.text("Download Page", comment: "Open the release page after an update failure")),
            .init(choice: .cancel, title: L10n.text("Close", comment: "Dismiss the update failure"))
        ], defaultChoice: .cancel)
        AccessibilityAnnouncement.post(message, in: window)
    }
}
