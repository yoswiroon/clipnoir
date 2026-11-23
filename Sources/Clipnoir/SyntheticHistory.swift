import Foundation
import CryptoKit
import Synchronization
import CoreGraphics
import ImageIO
import Security
import ClipnoirCore

/// Public, deterministic fixture key: only for explicitly requested synthetic stores.
/// Never used by the normal application or its Keychain provider.
enum SyntheticHistory {
    struct Keys: DataKeyProvider {
        func existingKey() throws -> SymmetricKey? { SymmetricKey(data: Data(repeating: 0x53, count: 32)) }
        func createKey() throws -> SymmetricKey { SymmetricKey(data: Data(repeating: 0x53, count: 32)) }
        func deleteKey() throws {}
    }
    enum KeyFixture: String, Sendable { case missing, wrong, unavailable }
    private struct UnavailableKeys: DataKeyProvider {
        let recoveryFlag: URL

        func existingKey() throws -> SymmetricKey? {
            guard FileManager.default.fileExists(atPath: recoveryFlag.path) else {
                throw HistoryStoreError.keychainFailure(for: errSecAuthFailed) ?? .keyUnavailable
            }
            return try keys.existingKey()
        }
        func createKey() throws -> SymmetricKey { throw HistoryStoreError.keyUnavailable }
        func deleteKey() throws { throw HistoryStoreError.keyUnavailable }
    }
    /// Fault injection is session-local. Only an explicit reset enables key creation.
    final class FixtureKeys: DataKeyProvider {
        private struct State {
            var key: SymmetricKey?
            var mayCreate = false
        }
        private let state: Mutex<State>
        init(_ fixture: KeyFixture) {
            state = Mutex(State(key: fixture == .wrong ? SymmetricKey(data: Data(repeating: 0x57, count: 32)) : nil))
        }
        func existingKey() throws -> SymmetricKey? { state.withLock { $0.key } }
        func createKey() throws -> SymmetricKey {
            try state.withLock {
                guard $0.mayCreate else { throw HistoryStoreError.keyMissing }
                let key = SymmetricKey(size: .bits256)
                $0.key = key
                return key
            }
        }
        func deleteKey() throws { state.withLock { $0.key = nil; $0.mayCreate = true } }
    }
    private final class ResettableFixtureKeys: DataKeyProvider {
        private let url: URL
        private let reset = Mutex(false)
        init(directory: URL) { url = directory.appendingPathComponent(".fixture-key") }

        func existingKey() throws -> SymmetricKey? {
            try reset.withLock { wasReset in
                if FileManager.default.fileExists(atPath: url.path) {
                    let data = try Data(contentsOf: url)
                    guard data.count == 32 else { throw HistoryStoreError.keyUnusable }
                    return SymmetricKey(data: data)
                }
                return wasReset ? nil : try keys.existingKey()
            }
        }
        func createKey() throws -> SymmetricKey {
            try reset.withLock { _ in
                let key = SymmetricKey(size: .bits256)
                try key.withUnsafeBytes { try Data($0).write(to: url, options: .atomic) }
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
                return key
            }
        }
        func deleteKey() throws {
            try reset.withLock { wasReset in
                if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
                wasReset = true
            }
        }
    }
    static func provider(fixture: KeyFixture?, directory: URL) -> any DataKeyProvider {
        switch fixture {
        case .unavailable: UnavailableKeys(recoveryFlag: directory.appendingPathComponent("key-available"))
        case let .some(fixture): FixtureKeys(fixture)
        case nil: ResettableFixtureKeys(directory: directory)
        }
    }
    static let keys = Keys()
    static func benchmarkEntries() -> [IndexEntry] {
        (0..<500).map { n in
            let date = Date(timeIntervalSince1970: 1_795_000_000 - Double(n * 60))
            return IndexEntry(id: UUID(), kind: .text, createdAt: date, lastUsedAt: date,
                sourceApp: SourceApp(bundleID: "com.apple.Notes", name: "Notes"),
                byteSize: 32, charCount: 32, preview: "Synthetic history item \(n)", searchText: "Synthetic history item \(n)")
        }
    }
    static func seed(_ directory: URL, count: Int? = nil, extraPins: Int = 0) async throws {
        // Refuse existing stores so this dev command cannot overwrite history.
        guard !FileManager.default.fileExists(atPath: directory.appendingPathComponent("clipnoir.sqlite").path) else {
            throw HistoryStoreError.invalidItem
        }
        let store = try HistoryStore.open(directory: directory, keys: keys,
                                          limits: StoreLimits(maxUnpinnedItems: count ?? 500))
        if let count {
            let now = Date()
            for n in 0..<count {
                let text = "Synthetic history item \(n)"
                let date = now.addingTimeInterval(-Double(n * 60))
                let item = NewItem(kind: .text, sourceApp: SourceApp(bundleID: "com.apple.Notes", name: "Notes"),
                    representations: [.init(type: CapturePolicy.plainType, data: Data(text.utf8))],
                    preview: text, searchText: text, charCount: text.count, createdAt: date)
                _ = try await store.add(item, now: now)
            }
            try await store.close()
            return
        }
        let apps = [("com.apple.Notes", "Notes"), ("com.apple.Safari", "Safari"), ("com.apple.Terminal", "Terminal"), ("com.apple.finder", "Finder"), ("com.apple.mail", "Mail")]
        let texts = ["Planning the next meeting", "สรุปประชุมวันจันทร์: ย้ายเดดไลน์ไป 28 พ.ย.",
                     "Monday notes\nReview the plan and deadlines.\nPrepare the meeting agenda.",
                     "https://github.com/yoswiroon/clipnoir", "SELECT * FROM orders WHERE status = 'paid';"]
        for (n, text) in texts.enumerated() {
            let app = apps[n % apps.count]
            let date = Date().addingTimeInterval(-Double(n * 29000 + 120))
            let snapshot = PasteboardSnapshot(changeCount: n, representations: [.init(type: CapturePolicy.plainType, data: Data(text.utf8))],
                sourceApp: SourceApp(bundleID: app.0, name: app.1), createdAt: date)
            if case .record(let item) = CapturePolicy.decide(snapshot, state: CaptureState()).decision { _ = try await store.add(item, now: date) }
        }
        let labelled = [
            (label: "ที่อยู่ส่งของ", text: "99/1 ถ.สุขุมวิท คลองเตย กรุงเทพฯ 10110", hoursAgo: 3, pinned: true),
            (label: "Zoom ID ทีม", text: "812 4471 0093", hoursAgo: 2, pinned: true),
            (label: "Agenda", text: "Design review at 2 pm", hoursAgo: 0.1, pinned: false)
        ]
        for fixture in labelled {
            let date = Date().addingTimeInterval(-fixture.hoursAgo * 3600)
            let item = NewItem(kind: .text, sourceApp: SourceApp(bundleID: "com.apple.Notes", name: "Notes"),
                representations: [.init(type: CapturePolicy.plainType, data: Data(fixture.text.utf8))],
                preview: fixture.text, searchText: fixture.text, charCount: fixture.text.count, createdAt: date)
            let added = try await store.add(item, now: date)
            _ = try await store.setLabel(added.entry.id, label: fixture.label)
            if !fixture.pinned { _ = try await store.setPinned(added.entry.id, false) }
        }
        let secretFixtures: [(length: Int, minutesAgo: Double, app: SourceApp, source: SecretSource, label: String?)] = [
            (40, 5, SourceApp(bundleID: "com.apple.Terminal", name: "Terminal"), .pattern, "AWS staging"),
            (16, 31, SourceApp(bundleID: "com.1password.1password", name: "1Password"), .concealed, nil)
        ]
        for fixture in secretFixtures {
            let text = "DEMO-ONLY-" + String(repeating: "0", count: fixture.length - 10)
            let date = Date().addingTimeInterval(-fixture.minutesAgo * 60)
            let expiry = date.addingTimeInterval(TimeInterval(SecretSettings.defaultExpirySeconds))
            let item = NewItem(kind: .text, sourceApp: fixture.app,
                representations: [.init(type: CapturePolicy.plainType, data: Data(text.utf8))],
                preview: "", searchText: "", charCount: text.count, createdAt: date,
                isSecret: true, secretSource: fixture.source, expiresAt: expiry)
            let added = try await store.add(item, now: date)
            if let label = fixture.label {
                _ = try await store.setLabel(added.entry.id, label: label)
                _ = try await store.setPinned(added.entry.id, false, now: date)
            }
        }
        for (n, dimensions) in [(640, 480), (1440, 900)].enumerated() {
            guard let context = CGContext(data: nil, width: dimensions.0, height: dimensions.1, bitsPerComponent: 8,
                bytesPerRow: dimensions.0 * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { throw HistoryStoreError.invalidItem }
            context.setFillColor(CGColor(red: 0.3, green: 0.5, blue: 0.6, alpha: 1)); context.fill(CGRect(x: 0, y: 0, width: dimensions.0, height: dimensions.1))
            let data = NSMutableData()
            guard let image = context.makeImage(), let destination = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { throw HistoryStoreError.invalidItem }
            CGImageDestinationAddImage(destination, image, nil)
            guard CGImageDestinationFinalize(destination) else { throw HistoryStoreError.invalidItem }
            let date = Date().addingTimeInterval(-Double(1200 + n * 600))
            let snapshot = PasteboardSnapshot(changeCount: n, representations: [.init(type: "public.png", data: data as Data)],
                sourceApp: SourceApp(bundleID: "com.apple.Safari", name: "Safari"), createdAt: date)
            if case .record(let item) = CapturePolicy.decide(snapshot, state: CaptureState()).decision {
                let added = try await store.add(item, now: date)
                if n == 1 { _ = try await store.setSecret(added.entry.id, true, now: date) }
            }
        }
        for (index, paths) in [["/etc/hosts"], ["/etc/hosts", "/etc/shells"]].enumerated() {
            let date = Date().addingTimeInterval(-Double((index + 1) * 3600))
            let snapshot = PasteboardSnapshot(changeCount: 9 + index, representations: [], fileURLs: paths.map { URL(fileURLWithPath: $0) },
                sourceApp: SourceApp(bundleID: "com.apple.finder", name: "Finder"), createdAt: date)
            if case .record(let item) = CapturePolicy.decide(snapshot, state: CaptureState()).decision { _ = try await store.add(item, now: date) }
        }
        let now = Date()
        for n in 0..<extraPins {
            let text = "Synthetic pin \(n + 1) · สรุปประชุม"
            let date = now.addingTimeInterval(-Double(n + 1) * 60)
            let item = NewItem(kind: .text, sourceApp: SourceApp(bundleID: "com.apple.Notes", name: "Notes"),
                representations: [.init(type: CapturePolicy.plainType, data: Data(text.utf8))],
                preview: text, searchText: text, charCount: text.count, createdAt: date)
            let added = try await store.add(item, now: now)
            _ = try await store.setPinned(added.entry.id, true, now: now)
        }
        try await store.close()
    }
}
