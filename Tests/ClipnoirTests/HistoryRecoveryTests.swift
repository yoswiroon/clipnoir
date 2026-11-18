import Foundation
import Testing
import ClipnoirCore
@testable import Clipnoir

@Test func fixtureKeysRefuseCreationUntilReset() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let original = try HistoryStore.open(directory: directory, keys: SyntheticHistory.keys)
    try await original.close()
    let missing = SyntheticHistory.FixtureKeys(.missing)
    #expect(throws: HistoryStoreError.keyMissing) { _ = try missing.createKey() }
    #expect(try missing.existingKey() == nil)
    #expect(throws: HistoryStoreError.keyMissing) {
        _ = try HistoryStore.open(directory: directory, keys: missing)
    }
    #expect(try missing.existingKey() == nil)
    let wrong = SyntheticHistory.FixtureKeys(.wrong)
    #expect(throws: HistoryStoreError.keyMismatch) {
        _ = try HistoryStore.open(directory: directory, keys: wrong)
    }
    try HistoryStore.reset(directory: directory, keys: missing)
    let fresh = try HistoryStore.open(directory: directory, keys: missing)
    #expect(try missing.existingKey() != nil)
    #expect(try await fresh.stats().itemCount == 0)
    try await fresh.close()
}

@Test @MainActor func recoveryKeepsFixtureDirectoryAndClearsHistory() async throws {
    for fixture in [SyntheticHistory.KeyFixture.missing, .wrong] {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let original = try HistoryStore.open(directory: directory, keys: SyntheticHistory.keys)
        _ = try await original.add(NewItem(kind: .text,
            representations: [Representation(type: CapturePolicy.plainType, data: Data("fixture".utf8))],
            preview: "fixture", searchText: "fixture", charCount: 7, createdAt: Date()), now: Date())
        try await original.close()
        let sentinel = directory.appendingPathComponent("unrelated")
        try Data().write(to: sentinel)
        let model = HistoryModel()
        await model.load(directory: directory, keyFixture: fixture)
        #expect(model.failure == (fixture == .missing ? .keyLost : .keyWrong))
        await model.retry()
        #expect(model.failure == (fixture == .missing ? .keyLost : .keyWrong))
        await model.resetAndReload()
        #expect(model.state == .ready)
        #expect(model.index.results().orderedItems.isEmpty)
        #expect(FileManager.default.fileExists(atPath: sentinel.path))
    }
}

@Test func keyFixtureParserIsStrict() {
    #expect(PanelDevOptions.parse(["--key-fixture", "missing"])?.keyFixture == .missing)
    #expect(PanelDevOptions.parse(["--key-fixture", "wrong"])?.keyFixture == .wrong)
    #expect(PanelDevOptions.parse(["--key-fixture", "wrong", "--show-panel"])?.show == true)
    for arguments in [["--key-fixture"], ["--key-fixture", "other"],
                      ["--key-fixture", "missing", "--key-fixture", "wrong"],
                      ["--key-fixture", "missing", "--appearance", "dark"],
                      ["--key-fixture", "missing", "--unknown"]] {
        #expect(PanelDevOptions.parse(arguments) == nil)
    }
}

@Test @MainActor func loadCanRetryAfterReadFailure() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let directory = root.appendingPathComponent("history")
    try Data().write(to: directory) // A file cannot be opened as a history directory.
    let model = HistoryModel()
    await model.load(directory: directory)
    #expect(model.failure == .unreadable)
    await model.resetAndReload() // Read failures must never authorize deletion.
    #expect(FileManager.default.fileExists(atPath: directory.path))
    #expect(model.failure == .unreadable)
    try FileManager.default.removeItem(at: directory)
    await model.load() // Retains the fixture directory/provider, never the real store.
    #expect(model.state == .ready)
    #expect(FileManager.default.fileExists(atPath: directory.appendingPathComponent("clipnoir.sqlite").path))
}
