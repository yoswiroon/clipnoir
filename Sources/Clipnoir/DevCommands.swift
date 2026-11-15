import AppKit
import QuartzCore

@MainActor
enum DevCommands {
    enum Command { case normal, benchmark(Int), checkAX, pasteTest, login(String), keystore(String), capture(String) }
    static func parse(_ args: [String]) -> Command {
        if args.isEmpty { return .normal }
        switch args.first {
        case "--check-ax" where args.count == 1: return .checkAX
        case "--paste-test" where args.count == 1: return .pasteTest
        case "--bench-panel" where args.count == 2:
            if let n = Int(args[1]), n > 0 { return .benchmark(n) }
        case "--login-item" where args.count == 2:
            if ["status", "register", "unregister"].contains(args[1]) { return .login(args[1]) }
        case "--keystore" where args.count == 2:
            if ["create", "read", "create-fallback", "delete"].contains(args[1]) { return .keystore(args[1]) }
        case "--capture-fixture" where args.count <= 2:
            if args.count == 1 { return .capture("none") }
            if ["none", "readonly"].contains(args[1]) { return .capture(args[1]) }
        default: break
        }
        let usage = "Usage: Clipnoir [--check-ax | --paste-test | --login-item status|register|unregister | --keystore create|read|create-fallback|delete | --capture-fixture [none|readonly] | --bench-panel N]\n"
        FileHandle.standardError.write(Data(usage.utf8))
        exit(2)
    }
    static func runHeadless(_ command: Command) async {
        switch command {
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
        case .keystore(let action): exit(KeyStoreSpike.run(action))
        default: return
        }
    }
}
