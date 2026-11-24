import ClipnoirCore
import Foundation
import Security

enum UpdateInstallError: Error, Equatable {
    case notWritable, translocated, downloadFailed, invalidImage, signatureFailed, notNewer, diskFull, installFailed

    static func diskIsFull(_ error: any Error) -> Bool {
        let nsError = error as NSError
        if nsError.domain == NSCocoaErrorDomain && nsError.code == NSFileWriteOutOfSpaceError { return true }
        if nsError.domain == NSPOSIXErrorDomain && [Int(ENOSPC), Int(EDQUOT)].contains(nsError.code) { return true }
        return (nsError.userInfo[NSUnderlyingErrorKey] as? NSError).map(diskIsFull) ?? false
    }
}

enum UpdateLocation {
    static func refusal(path: String, writable: Bool, readOnly: Bool) -> UpdateInstallError? {
        if path.contains("/AppTranslocation/") { return .translocated }
        if !writable || readOnly { return .notWritable }
        return nil
    }

    static func check(_ app: URL) throws {
        let canonicalPath = app.resolvingSymlinksInPath().path
        let parent = app.deletingLastPathComponent()
        let writable = FileManager.default.isWritableFile(atPath: parent.path)
        let readOnly = (try? parent.resourceValues(forKeys: [.volumeIsReadOnlyKey]).volumeIsReadOnly) ?? false
        if let refusal = refusal(path: app.path, writable: true, readOnly: false)
            ?? refusal(path: canonicalPath, writable: writable, readOnly: readOnly) { throw refusal }
    }
}

enum UpdateSignature {
    static func runningRequirement() throws -> SecRequirement {
        var running: SecCode?
        var staticCode: SecStaticCode?
        var requirement: SecRequirement?
        let flags = SecCSFlags()
        guard SecCodeCopySelf(flags, &running) == errSecSuccess, let running,
              SecCodeCopyStaticCode(running, flags, &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopyDesignatedRequirement(staticCode, flags, &requirement) == errSecSuccess,
              let requirement else { throw UpdateInstallError.signatureFailed }
        return requirement
    }

    static func check(_ app: URL, against requirement: SecRequirement) throws {
        var code: SecStaticCode?
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code,
              SecStaticCodeCheckValidity(code, flags, requirement) == errSecSuccess else {
            throw UpdateInstallError.signatureFailed
        }
    }
}

enum UpdateInstaller {
    enum Source: Sendable { case remote(URL?), fixture(URL?) }
    enum Phase: Sendable { case downloading, checking, installing }

    struct Target: Sendable {
        let app: URL
        let identifier: String?
        let version: String
        let relaunchArguments: [String]
    }

    @concurrent
    static func prepare(_ release: UpdateRelease, source: Source, target: Target,
                        phase: @MainActor @Sendable (Phase) -> Void,
                        progress: @escaping @Sendable (UpdateDownloadProgress) -> Void) async throws -> UpdateSwap {
        var fallback = UpdateInstallError.installFailed
        do {
            try UpdateLocation.check(target.app)
            guard release.isNewer(than: target.version) else { throw UpdateInstallError.notNewer }
            let fileID = try UpdateSwap.fileID(of: target.app)
            let requirement = try UpdateSignature.runningRequirement()
            let fm = FileManager.default
            let token = UUID().uuidString
            let work = fm.temporaryDirectory.resolvingSymlinksInPath()
                .appendingPathComponent("Clipnoir-update-" + token, isDirectory: true)
            let mount = work.appendingPathComponent("image", isDirectory: true)
            let parent = target.app.deletingLastPathComponent()
            let staged = parent.appendingPathComponent(".Clipnoir-update-" + token + ".app", isDirectory: true)
            var handedOff = false
            var ownsStage = false
            var mounted = false
            try fm.createDirectory(at: work, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            defer {
                if !handedOff {
                    if ownsStage { try? fm.removeItem(at: staged) }
                    if Self.detachIfMounted(mount, knownMounted: mounted) { try? fm.removeItem(at: work) }
                }
            }
            let image: URL
            switch source {
            case .fixture(let url):
                guard let url else { throw UpdateInstallError.downloadFailed }
                image = url
            case .remote(let url):
                guard let url else { throw UpdateInstallError.downloadFailed }
                image = work.appendingPathComponent("update.dmg")
                fallback = .downloadFailed
                await phase(.downloading)
                try await UpdateDownload.fetch(url, to: image, progress: progress)
            }
            try Task.checkCancellation()
            await phase(.checking)
            fallback = .invalidImage
            try fm.createDirectory(at: mount, withIntermediateDirectories: false)
            try run("/usr/bin/hdiutil", ["attach", "-nobrowse", "-readonly", "-noautoopen", "-mountpoint", mount.path, image.path],
                    failure: .invalidImage)
            mounted = true
            let candidate = mount.appendingPathComponent("Clipnoir.app", isDirectory: true)
            try check(candidate, target: target, requirement: requirement)

            try Task.checkCancellation()
            await phase(.installing)
            fallback = .installFailed
            try fm.createDirectory(at: staged, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
            ownsStage = true
            try run("/usr/bin/ditto", [candidate.path, staged.path], failure: .installFailed)
            try check(staged, target: target, requirement: requirement)
            // ditto keeps the mode of an existing directory. Preserve access to the installed bundle.
            if let mode = try fm.attributesOfItem(atPath: target.app.path)[.posixPermissions] {
                try fm.setAttributes([.posixPermissions: mode], ofItemAtPath: staged.path)
            }
            guard Self.detachIfMounted(mount, knownMounted: true) else { throw UpdateInstallError.installFailed }
            mounted = false
            try Task.checkCancellation()
            let swap = UpdateSwap(work: work, installed: target.app, staged: staged, installedFileID: fileID,
                                  relaunchArguments: target.relaunchArguments)
            try swap.writeHelper()
            handedOff = true
            return swap
        } catch {
            if Task.isCancelled { throw CancellationError() }
            if let failure = error as? UpdateInstallError { throw failure }
            if UpdateInstallError.diskIsFull(error) { throw UpdateInstallError.diskFull }
            if (error as? CocoaError)?.code == .fileWriteNoPermission ||
                (error as? CocoaError)?.code == .fileWriteVolumeReadOnly { throw UpdateInstallError.notWritable }
            throw fallback
        }
    }

    private static func check(_ app: URL, target: Target, requirement: SecRequirement) throws {
        guard let values = try? app.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true, values.isSymbolicLink == false else {
            throw UpdateInstallError.signatureFailed
        }
        try UpdateSignature.check(app, against: requirement)
        guard let bundle = Bundle(url: app), let identifier = target.identifier,
              bundle.bundleIdentifier == identifier else { throw UpdateInstallError.signatureFailed }
        guard UpdateRelease.isNewer(AppVersion(bundle: bundle).version, than: target.version) else {
            throw UpdateInstallError.notNewer
        }
    }

    private static func detachIfMounted(_ mount: URL, knownMounted: Bool) -> Bool {
        if !knownMounted {
            let path = URL(fileURLWithPath: mount.path, isDirectory: true)
            guard let volume = try? path.resourceValues(forKeys: [.volumeURLKey]).volume,
                  volume.resolvingSymlinksInPath().path == path.path else { return true }
        }
        do { try run("/usr/bin/hdiutil", ["detach", mount.path], failure: .installFailed) }
        catch {
            do { try run("/usr/bin/hdiutil", ["detach", mount.path, "-force"], failure: .installFailed) }
            catch { return false }
        }
        return true
    }

    private static func run(_ executable: String, _ arguments: [String], failure: UpdateInstallError) throws {
        let process = Process()
        let stderr = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ["LC_ALL": "C"]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = stderr
        try process.run()
        let diagnostics = stderr.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationReason == .exit, process.terminationStatus == 0 else {
            let detail = String(decoding: diagnostics, as: UTF8.self)
            if detail.contains("No space left on device") || detail.contains("Disk quota exceeded") {
                throw UpdateInstallError.diskFull
            }
            throw failure
        }
    }
}
