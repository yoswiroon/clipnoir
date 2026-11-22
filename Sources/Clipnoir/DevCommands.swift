import AppKit
import QuartzCore
import ClipnoirCore

@MainActor
enum DevCommands {
    enum Command { case dataDirectory(URL, options: PanelDevOptions), seed(URL), normal, historyStats, benchmark(Int), checkAX, pasteTest, login(String), keystore(String), capture(String) }
    static func parse(_ args: [String]) -> Command {
        if args.isEmpty { return .normal }
        switch args.first {
        case "--seed-synthetic" where args.count == 2: return .seed(URL(fileURLWithPath: args[1], isDirectory: true))
        case "--data-dir" where args.count >= 2:
            if !args[1].isEmpty, !args[1].hasPrefix("--"), let options = PanelDevOptions.parse(Array(args.dropFirst(2))) {
                let directory = URL(fileURLWithPath: args[1], isDirectory: true)
                if !isRealHistoryDirectory(directory) {
                    return .dataDirectory(directory, options: options)
                }
            }
        case "--history-stats" where args.count == 1: return .historyStats
        case "--check-ax" where args.count == 1: return .checkAX
        case "--paste-test" where args.count == 1: return .pasteTest
        case "--bench-panel" where args.count == 2:
            if let n = Int(args[1]), n > 0 { return .benchmark(n) }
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
        let usage = "Usage: Clipnoir [--data-dir <fixture-path> [--key-fixture missing|wrong|unavailable] [--reveal-without-auth] [(--show-panel [--share-mode] [--panel-query <text>] [--panel-select <n>] | --show-settings [--settings-tab general|privacy|history] | --show-first-run [--first-run-state \(states)]) [--appearance light|dark] [--language en|th] [--force-untrusted]] | --seed-synthetic <path> | --history-stats | --check-ax | --paste-test | --login-item status|register|unregister | --keystore status|ensure | --capture-fixture [none|readonly] | --bench-panel N]\n"
        FileHandle.standardError.write(Data(usage.utf8))
        exit(2)
    }
    private static func isRealHistoryDirectory(_ directory: URL) -> Bool {
        let real = HistoryStore.defaultDirectory().resolvingSymlinksInPath()
        let databaseName = "clipnoir.sqlite"
        return directory.standardizedFileURL.resolvingSymlinksInPath().path == real.path ||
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
        case .seed(let directory):
            do { try await Task.detached { try await SyntheticHistory.seed(directory) }.value; exit(0) }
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
