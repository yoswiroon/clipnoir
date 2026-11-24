import Foundation
import Security
import Testing
@testable import Clipnoir

@Test func selectsTheExactDiskImageFromARelease() throws {
    let fixture = Data("""
        {"tag_name":"v1.10.2","assets":[
            {"name":"Clipnoir-v1.10.2.dmg","browser_download_url":"https://github.com/prefixed"},
            {"name":"Clipnoir-1.10.2.dmg.sha256","browser_download_url":"https://github.com/checksum"},
            {"name":"clipnoir-1.10.2.dmg","browser_download_url":"https://github.com/lowercase"},
            {"name":"Clipnoir-1.10.2.dmg","browser_download_url":"https://github.com/exact"}
        ]}
        """.utf8)
    let release = try #require(try UpdateRelease.decode(fixture))
    #expect(release.version == "1.10.2")
    #expect(release.page.path.hasSuffix("/releases/tag/v1.10.2"))
    #expect(release.download?.path == "/exact")
    let noMatch = Data("""
        {"tag_name":"1.10.2","assets":[{"name":"Clipnoir-1.10.1.dmg","browser_download_url":"https://github.com/older"}]}
        """.utf8)
    let withoutMatchingAsset = try #require(try UpdateRelease.decode(noMatch))
    #expect(withoutMatchingAsset.download == nil)
}

@Test(arguments: [
    "https://github.com/releases", "https://GitHub.com:443/releases",
    "https://objects.githubusercontent.com/image", "https://release-assets.githubusercontent.com/image"
])
func allowsOnlyExpectedGitHubAssetURLs(_ url: String) {
    #expect(UpdateDownloadPolicy.allows(URL(string: url)))
}

@Test(arguments: [
    "http://github.com/releases", "https://github.com.evil.example/releases", "https://evilgithub.com/releases",
    "https://api.github.com/releases", "https://raw.githubusercontent.com/releases",
    "https://github.com@evil.example/releases", "https://user@github.com/releases", "https://github.com:444/releases",
    "https://release-assets.githubusercontent.com.evil.example/image", "file:///tmp/update.dmg"
])
func rejectsUnexpectedAssetURLs(_ url: String) {
    #expect(!UpdateDownloadPolicy.allows(URL(string: url)))
}

@Test func enforcesTheDownloadCapWithoutOverflow() {
    let limit = UpdateDownloadPolicy.maximumBytes
    #expect(limit == 100_000_000)
    #expect(UpdateDownloadPolicy.fits(received: 0, adding: limit))
    #expect(UpdateDownloadPolicy.fits(received: limit - 1, adding: 1))
    #expect(!UpdateDownloadPolicy.fits(received: 0, adding: limit + 1))
    #expect(!UpdateDownloadPolicy.fits(received: limit, adding: 1))
    #expect(!UpdateDownloadPolicy.fits(received: limit, adding: .max))
    #expect(!UpdateDownloadPolicy.fits(received: -1, adding: 1))
}

@Test func acceptsOnlyStrictlyNewerReleaseVersions() {
    #expect(UpdateRelease.isNewer("v1.10.0", than: "1.9.9"))
    #expect(UpdateRelease.isNewer("1.10.0", than: "1.10.0-rc.10"))
    #expect(!UpdateRelease.isNewer("1.10.0+build.2", than: "1.10.0+build.1"))
    #expect(!UpdateRelease.isNewer("1.10.0-rc.9", than: "1.10.0-rc.10"))
    #expect(!UpdateRelease.isNewer("1.10.0", than: "2.0.0"))
    #expect(!UpdateRelease.isNewer("latest", than: "1.10.0"))
    #expect(!UpdateRelease.isNewer("1.10.0", than: ""))
}

@Test func refusesTranslocatedAndUnwritableLocations() throws {
    let installed = "/Applications/Clipnoir.app"
    #expect(UpdateLocation.refusal(path: installed, writable: true, readOnly: false) == nil)
    #expect(UpdateLocation.refusal(path: installed, writable: false, readOnly: false) == .notWritable)
    #expect(UpdateLocation.refusal(path: installed, writable: true, readOnly: true) == .notWritable)
    #expect(UpdateLocation.refusal(path: "/tmp/AppTranslocation/UUID/d/Clipnoir.app", writable: false, readOnly: true) == .translocated)
    #expect(UpdateLocation.refusal(path: "/tmp/NotAppTranslocation/Clipnoir.app", writable: true, readOnly: false) == nil)
    try withUpdateTestDirectory { directory in
        try UpdateLocation.check(directory.appendingPathComponent("Clipnoir.app"))
    }
}

@Test func recognizesDiskFullErrorsWithoutUsingTheirDescriptions() {
    #expect(UpdateInstallError.diskIsFull(CocoaError(.fileWriteOutOfSpace)))
    let nested = CocoaError(.fileWriteUnknown, userInfo: [NSUnderlyingErrorKey: POSIXError(.ENOSPC)])
    #expect(UpdateInstallError.diskIsFull(nested))
    #expect(!UpdateInstallError.diskIsFull(CocoaError(.fileWriteNoPermission)))
}

@Test @MainActor func relaunchKeepsFixtureFlagsAndMakesRelativePathsAbsolute() throws {
    let arguments = ["--data-dir", "relative fixture", "--show-settings", "--language", "th",
                     "--fake-update", "0.0.9", "--fake-update-dmg", "relative update.dmg", "--simulate-reduce-motion"]
    let command = DevCommands.parse(arguments)
    let relaunch = DevCommands.updateRelaunchArguments(for: command, original: arguments)
    #expect(relaunch == ["--data-dir", URL(fileURLWithPath: arguments[1]).path, "--show-settings", "--language", "th",
                        "--fake-update", "0.0.9", "--fake-update-dmg", URL(fileURLWithPath: arguments[8]).path,
                        "--simulate-reduce-motion"])
    #expect(DevCommands.updateRelaunchArguments(for: .normal, original: []).isEmpty)
    #expect(PanelDevOptions.parse(["--fake-update-dmg", "image.dmg"]) == nil)
    #expect(PanelDevOptions.parse(["--fake-update", "0.0.9", "--fake-update-dmg", ""]) == nil)
}

@Test(arguments: [true, false])
func helperQuotesPathsAndArgumentsAndRestoresTheOldBundleWhenTheSwapFails(_ stageExists: Bool) throws {
    try withUpdateTestDirectory { root in
        let work = root.appendingPathComponent("work $dir")
        let installed = root.appendingPathComponent("Clipnoir's copy.app")
        let staged = root.appendingPathComponent("Clipnoir '$(false)'.app")
        let fm = FileManager.default
        try fm.createDirectory(at: work, withIntermediateDirectories: false)
        try fm.createDirectory(at: installed, withIntermediateDirectories: false)
        try Data("old".utf8).write(to: installed.appendingPathComponent("version"))
        if stageExists {
            try fm.createDirectory(at: staged, withIntermediateDirectories: false)
            try Data("new".utf8).write(to: staged.appendingPathComponent("version"))
        }
        let opener = root.appendingPathComponent("record open")
        let record = root.appendingPathComponent("open args")
        try Data("#!/bin/sh\nprintf '%s\\000' \"$@\" > \"$CLIPNOIR_TEST_OPEN_LOG\"\n".utf8).write(to: opener)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: opener.path)
        let script = work.appendingPathComponent("install helper.sh")
        try Data(UpdateSwap.script.replacingOccurrences(of: "/usr/bin/open", with: #""$parent/record open""#).utf8).write(to: script)
        let arguments = ["--data-dir", "test data's dir", "--fake-update-dmg", "test $image.dmg"]
        let identity = try UpdateSwap.fileID(of: installed)
        let status = try runUpdateTestProcess("/bin/sh", [script.path, String(Int32.max), work.path, installed.path, staged.path, identity]
                                              + arguments, environment: ["CLIPNOIR_TEST_OPEN_LOG": record.path])
        #expect(status == (stageExists ? 0 : 1))
        #expect(try String(contentsOf: installed.appendingPathComponent("version"), encoding: .utf8) == (stageExists ? "new" : "old"))
        let launched = try String(contentsOf: record, encoding: .utf8).split(separator: "\0").map(String.init)
        #expect(launched == ["-n", installed.path, "--args"] + arguments)
        #expect(!fm.fileExists(atPath: work.path))
        #expect(!fm.fileExists(atPath: staged.path))
        #expect(try fm.contentsOfDirectory(atPath: root.path).allSatisfy { !$0.hasPrefix(".Clipnoir-") })
    }
}

@Test func strictSignatureCheckRejectsAnAdHocBundleWithTheRightIdentifier() throws {
    try withUpdateTestDirectory { root in
        let bundle = root.appendingPathComponent("Clipnoir.app")
        let contents = bundle.appendingPathComponent("Contents")
        let executables = contents.appendingPathComponent("MacOS")
        let identifier = "io.github.yoswiroon.clipnoir.update-fixture"
        try FileManager.default.createDirectory(at: executables, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"),
                                        to: executables.appendingPathComponent("Clipnoir"))
        let info = ["CFBundleIdentifier": identifier, "CFBundleExecutable": "Clipnoir",
                    "CFBundlePackageType": "APPL", "CFBundleShortVersionString": "0.0.9", "CFBundleVersion": "9"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: contents.appendingPathComponent("Info.plist"))
        try #require(runUpdateTestProcess("/usr/bin/codesign", ["--force", "--sign", "-", bundle.path]) == 0)
        var adHoc: SecStaticCode?
        try #require(SecStaticCodeCreateWithPath(bundle as CFURL, [], &adHoc) == errSecSuccess)
        var itsRequirement: SecRequirement?
        try #require(SecCodeCopyDesignatedRequirement(try #require(adHoc), [], &itsRequirement) == errSecSuccess)
        try UpdateSignature.check(bundle, against: try #require(itsRequirement))

        // Like the release's requirement, this requires both the identifier and a certificate leaf.
        let hash = "0123456789abcdef0123456789abcdef01234567"
        let expression = "identifier \"\(identifier)\" and certificate leaf = H\"\(hash)\"" as CFString
        var releaseRequirement: SecRequirement?
        try #require(SecRequirementCreateWithString(expression, [], &releaseRequirement) == errSecSuccess)
        let required = try #require(releaseRequirement)
        #expect(throws: UpdateInstallError.signatureFailed) {
            try UpdateSignature.check(bundle, against: required)
        }
    }
}

private func withUpdateTestDirectory(_ test: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Clipnoir update test \(UUID())")
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: directory) }
    try test(directory)
}

private func runUpdateTestProcess(_ executable: String, _ arguments: [String], environment: [String: String]? = nil) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    process.environment = environment
    process.standardInput = FileHandle.nullDevice
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}
