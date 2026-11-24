import AppKit
import QuartzCore
import ClipnoirCore

@MainActor
enum DevCommands {
    struct PanelBenchmark {
        let count: Int
        var directory: URL?
        var idleSeconds = 0
        var referenceBare = false

        @MainActor init?(_ args: ArraySlice<String>) {
            guard let first = args.first, let count = Int(first), (1...1_000).contains(count) else { return nil }
            self.count = count
            var options = args.dropFirst()
            while let option = options.popFirst() {
                switch option {
                case "--data-dir" where directory == nil:
                    guard let path = options.popFirst(), let fixture = DevCommands.fixtureDirectory(path) else { return nil }
                    directory = fixture
                case "--idle-seconds" where idleSeconds == 0:
                    guard let value = options.popFirst(), let seconds = Int(value), (1...600).contains(seconds) else { return nil }
                    idleSeconds = seconds
                case "--reference-bare" where !referenceBare:
                    referenceBare = true
                default: return nil
                }
            }
            if referenceBare, directory != nil { return nil }
        }
    }

    enum Command {
        case dataDirectory(URL, options: PanelDevOptions), seed(URL, count: Int?, extraPins: Int), normal, historyStats
        case benchmark(PanelBenchmark), benchmarkLaunch(URL, sampleFootprint: Bool), benchmarkPaste(URL)
        case checkAX, pasteTest, login(String), keystore(String), capture(String)

        var fixtureDirectory: URL? {
            switch self {
            case .dataDirectory(let directory, _), .benchmarkLaunch(let directory, _), .benchmarkPaste(let directory): directory
            case .benchmark(let options): options.directory
            default: nil
            }
        }

        var isPerformanceRun: Bool {
            switch self {
            case .benchmark, .benchmarkLaunch, .benchmarkPaste: true
            default: false
            }
        }

    }
    static func parse(_ args: [String]) -> Command {
        if args.isEmpty { return .normal }
        switch args.first {
        case "--seed-synthetic" where args.count == 2 || args.count == 4:
            if let directory = fixtureDirectory(args[1]) {
                if args.count == 2 { return .seed(directory, count: nil, extraPins: 0) }
                if args[2] == "--count", let count = Int(args[3]), (1...2_000).contains(count) {
                    return .seed(directory, count: count, extraPins: 0)
                }
                if args[2] == "--extra-pins", let pins = Int(args[3]), (1...100).contains(pins) {
                    return .seed(directory, count: nil, extraPins: pins)
                }
            }
        case "--data-dir" where args.count >= 2:
            if let directory = fixtureDirectory(args[1]), let options = PanelDevOptions.parse(Array(args.dropFirst(2))) {
                return .dataDirectory(directory, options: options)
            }
        case "--history-stats" where args.count == 1: return .historyStats
        case "--check-ax" where args.count == 1: return .checkAX
        case "--paste-test" where args.count == 1: return .pasteTest
        case "--bench-panel":
            if let options = PanelBenchmark(args.dropFirst()) { return .benchmark(options) }
        case "--bench-launch", "--paste-test":
            if args.count >= 3, args[1] == "--data-dir", let directory = fixtureDirectory(args[2]) {
                if args[0] == "--paste-test", args.count == 3 { return .benchmarkPaste(directory) }
                if args[0] == "--bench-launch", args.count == 3 || (args.count == 4 && args[3] == "--sample-footprint") {
                    return .benchmarkLaunch(directory, sampleFootprint: args.count == 4)
                }
            }
        case "--login-item" where args.count == 2:
            if ["status", "register", "unregister"].contains(args[1]) { return .login(args[1]) }
        case "--keystore" where args.count == 2:
            if ["status", "ensure"].contains(args[1]) { return .keystore(args[1]) }
        case "--capture-fixture" where args.count <= 2:
            if args.count == 1 { return .capture("none") }
            if ["none", "readonly"].contains(args[1]) { return .capture(args[1]) }
        default: break
        }
        let states = FirstRunFixture.allCases.map(\.rawValue).joined(separator: "|")
        let usage = "Usage: Clipnoir [--data-dir <fixture-path> [--capture-visible] [--simulate-reduce-transparency] [--simulate-increase-contrast] [--simulate-reduce-motion] [--fake-update <version> [--fake-update-dmg <path>]] [--key-fixture missing|wrong|unavailable] [--reveal-without-auth] [(--show-panel [--share-mode] [--panel-query <text>] [--panel-select <n>] | --show-settings [--settings-tab general|privacy|history] | --show-first-run [--first-run-state \(states)]) [--appearance light|dark] [--language en|th] [--force-untrusted]] | --seed-synthetic <path> [--count N | --extra-pins N] | --history-stats | --check-ax | --paste-test [--data-dir <fixture-path>] | --login-item status|register|unregister | --keystore status|ensure | --capture-fixture [none|readonly] | --bench-launch --data-dir <fixture-path> [--sample-footprint] | --bench-panel N [--data-dir <fixture-path> | --reference-bare] [--idle-seconds S]]\n"
        FileHandle.standardError.write(Data(usage.utf8))
        exit(2)
    }

    static func updateRelaunchArguments(for command: Command, original: [String]) -> [String] {
        guard case .dataDirectory(let directory, let options) = command else { return [] }
        // Launch Services may use a different working directory on the next launch.
        var flags = Array(original.dropFirst(2))
        if let dmg = options.fakeUpdateDMG, let flag = flags.firstIndex(of: "--fake-update-dmg") {
            flags[flag + 1] = dmg.path
        }
        return ["--data-dir", directory.standardizedFileURL.path] + flags
    }

    private static func fixtureDirectory(_ path: String) -> URL? {
        guard !path.isEmpty, !path.hasPrefix("--") else { return nil }
        let directory = URL(fileURLWithPath: path, isDirectory: true)
        return isRealHistoryDirectory(directory) ? nil : directory
    }
    private static func isRealHistoryDirectory(_ directory: URL) -> Bool {
        let real = HistoryStore.defaultDirectory().resolvingSymlinksInPath()
        let fixture = directory.standardizedFileURL.resolvingSymlinksInPath()
        let databaseName = "clipnoir.sqlite"
        return fixture.path == real.path || fixture.path.hasPrefix(real.path + "/") ||
            directory.appendingPathComponent(databaseName).resolvingSymlinksInPath().path ==
            real.appendingPathComponent(databaseName).resolvingSymlinksInPath().path
    }
    private static func historyStats() async -> Int32 {
        await Task.detached {
            let directory = HistoryStore.defaultDirectory()
            guard HistoryStore.exists(in: directory) else {
                print("items=0 pinned=0 bytes=0 text=0 image=0 file=0 undecryptable=0 last_kind=none last_reps=0 last_chars=0")
                return Int32(0)
            }
            do {
                let store = try HistoryStore.openReadOnly(directory: directory, keys: KeychainDataKeyProvider())
                let result = try await store.diagnostics()
                try await store.close()
                print("items=\(result.totals.itemCount) pinned=\(result.totals.pinnedCount) bytes=\(result.totals.totalBytes) text=\(result.textCount) image=\(result.imageCount) file=\(result.fileCount) undecryptable=\(result.undecryptableCount) last_kind=\(result.lastKind?.rawValue ?? "none") last_reps=\(result.lastRepresentationCount) last_chars=\(result.lastCharacterCount)")
                return Int32(0)
            } catch {
                let name = (error as? HistoryStoreError)?.caseName ?? "io"
                print("error=\(name)")
                return Int32(1)
            }
        }.value
    }
    static func runHeadless(_ command: Command) async {
        switch command {
        case .seed(let directory, let count, let extraPins):
            do {
                try await Task.detached {
                    try await SyntheticHistory.seed(directory, count: count, extraPins: extraPins)
                }.value
                exit(0)
            }
            catch { print("error=\((error as? HistoryStoreError)?.caseName ?? "io")"); exit(1) }
        case .historyStats: exit(await historyStats())
        case .checkAX:
            print("ax_trusted=\(PasteEngine.trusted)")
            exit(0)
        case .pasteTest:
            let copied = PasteEngine.copy("clipnoir-paste-test")
            try? await Task.sleep(for: .milliseconds(1500))
            let result = PasteEngine.post(start: CACurrentMediaTime())
            print("ax_trusted=\(PasteEngine.trusted) secure_input=\(result.secure) posted=\(result.posted)")
            exit(copied && result.posted ? 0 : 1)
        case .login(let action): exit(LoginItem.run(action))
        case .keystore(let action): exit(KeychainDataKeyProvider.run(action))
        default: return
        }
    }
}
