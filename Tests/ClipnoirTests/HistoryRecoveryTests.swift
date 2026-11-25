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
    #expect(PanelDevOptions.parse(["--key-fixture", "unavailable"])?.keyFixture == .unavailable)
    #expect(PanelDevOptions.parse(["--key-fixture", "wrong", "--show-panel"])?.show == true)
    for arguments in [["--key-fixture"], ["--key-fixture", "other"],
                      ["--key-fixture", "missing", "--key-fixture", "wrong"],
                      ["--key-fixture", "missing", "--appearance", "dark"],
                      ["--key-fixture", "missing", "--unknown"]] {
        #expect(PanelDevOptions.parse(arguments) == nil)
    }
}

@Test @MainActor func unavailableFixtureRecoversWithoutReset() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HistoryStore.open(directory: directory, keys: SyntheticHistory.keys)
    let now = Date()
    let item = NewItem(kind: .text, representations: [.init(type: CapturePolicy.plainType, data: Data([65]))],
                       preview: "A", searchText: "A", charCount: 1, createdAt: now)
    let id = try await store.add(item, now: now).entry.id
    try await store.close()

    let model = HistoryModel()
    await model.load(directory: directory, keyFixture: .unavailable)
    #expect(model.failure == .keyUnavailable)
    await model.resetAndReload()
    await model.retryUnavailableKey()
    #expect(model.failure == .keyUnavailable)
    try Data().write(to: directory.appendingPathComponent("key-available"))
    await model.retryUnavailableKey()
    #expect(model.state == .ready)
    #expect(model.index.entry(for: id) != nil)
}

@Test func shareModeRequiresAnExplicitScreenshotLaunch() {
    #expect(PanelDevOptions.parse(["--show-panel", "--share-mode"])?.shareMode == true)
    #expect(PanelDevOptions.parse(["--show-panel"])?.shareMode == false)
    #expect(PanelDevOptions.parse(["--share-mode"]) == nil)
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

@Test func revealBypassIsAnExplicitDevOption() {
    #expect(PanelDevOptions.parse([])?.revealWithoutAuth == false)
    #expect(PanelDevOptions.parse(["--reveal-without-auth"])?.revealWithoutAuth == true)
    #expect(PanelDevOptions.parse(["--show-panel", "--reveal-without-auth"])?.revealWithoutAuth == true)
    #expect(PanelDevOptions.parse(["--reveal-without-auth", "--reveal-without-auth"]) == nil)
}

@Test @MainActor func modelSweepsExpiredSecretsAtLaunchAndWhileRunning() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = try HistoryStore.open(directory: directory, keys: SyntheticHistory.keys)
    let now = Date()
    let first = NewItem(kind: .text, representations: [.init(type: CapturePolicy.plainType, data: Data([65]))],
        preview: "", searchText: "", charCount: 1, createdAt: now, isSecret: true,
        secretSource: .manual, expiresAt: now.addingTimeInterval(-1))
    let expiredID = try await store.add(first, now: now).entry.id
    try await store.close()
    let model = HistoryModel()
    await model.load(directory: directory)
    #expect(model.state == .ready)
    #expect(model.index.entry(for: expiredID) == nil)
    let clock = ContinuousClock()
    var changes = 0
    model.onChange = { changes += 1 }
    var next = first
    next.representations = [.init(type: CapturePolicy.plainType, data: Data([66]))]
    next.expiresAt = Date().addingTimeInterval(0.5)
    await model.add(next)
    #expect(model.index.results(filter: .secrets).history.count == 1)
    let deadline = clock.now + .seconds(4)
    while changes < 2, clock.now < deadline {
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(changes == 2)
    #expect(model.index.results(filter: .secrets).history.isEmpty)
    let readOnly = try HistoryStore.openReadOnly(directory: directory, keys: SyntheticHistory.keys)
    #expect(try await readOnly.stats().itemCount == 0)
    try await readOnly.close()
}

@Test func syntheticSeedIncludesTheThreeMaskedFixtures() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await SyntheticHistory.seed(directory)
    let store = try HistoryStore.openReadOnly(directory: directory, keys: SyntheticHistory.keys)
    let entries = try await store.loadIndex().entries.filter(\.isSecret)
    let allFieldsEmpty = entries.allSatisfy { $0.preview.isEmpty && $0.searchText.isEmpty }
    #expect(entries.count == 3)
    #expect(allFieldsEmpty)
    let foundTerminal = entries.contains {
        $0.label == "AWS staging" && $0.sourceApp.bundleID == "com.apple.Terminal" && $0.secretSource == .pattern && $0.charCount == 40
    }
    let found1Password = entries.contains {
        $0.label == nil && $0.sourceApp.bundleID == "com.1password.1password" && $0.secretSource == .concealed && $0.charCount == 16
    }
    let foundImage = entries.contains { $0.kind == .image && $0.secretSource == .manual }
    #expect(foundTerminal)
    #expect(found1Password)
    #expect(foundImage)
    try await store.close()
}

@Test @MainActor func fixtureHistoryPrewarmsAndBackfillsThumbnails() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    try await SyntheticHistory.seed(directory)
    let store = try HistoryStore.open(directory: directory, keys: SyntheticHistory.keys)
    let entries = try await store.loadIndex().entries
    guard let readyID = entries.first(where: { $0.kind == .image && !$0.isSecret })?.id,
          let missingID = entries.first(where: { $0.kind == .image && $0.isSecret })?.id else {
        throw HistoryStoreError.itemNotFound
    }
    _ = try await store.setSecret(missingID, false)
    try await store.close()

    let model = HistoryModel()
    let thumbnails = model.thumbnails
    thumbnails.onAvailabilityChange = { [weak thumbnails] id in
        // Simulate the visible row asking for a thumbnail as soon as backfill commits.
        if id == missingID { thumbnails?.request(id) }
    }
    await model.load(directory: directory)
    let clock = ContinuousClock()
    func waitForCache(_ id: ItemID) async throws -> Bool {
        let deadline = clock.now + .seconds(4)
        while thumbnails.cached(id) == nil, clock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        return thumbnails.cached(id) != nil
    }
    #expect(try await waitForCache(readyID))
    #expect(try await waitForCache(missingID))

    thumbnails.setSharing(true)
    let clearedForSharing = !thumbnails.hasCachedImages && thumbnails.request(readyID) == nil
    #expect(clearedForSharing)
    thumbnails.setSharing(false)
    try await model.setSecret(missingID, true)
    let clearedForSecret = thumbnails.cached(missingID) == nil
    #expect(clearedForSecret)
    try await model.setSecret(missingID, false)
    #expect(try await waitForCache(missingID))
    try await model.clearUnpinned()
    #expect(!thumbnails.hasCachedImages)
    await model.finishForTermination()
}
