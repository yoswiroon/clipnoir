import AppKit

@MainActor
enum AppTermination {
    static func request(on target: NSObject = NSApplication.shared) {
        // AppKit can enter a nested run loop while waiting for .terminateLater.
        // Start it from the run loop so the main queue can run the drain and deadline.
        target.perform(#selector(NSApplication.terminate(_:)), with: nil, afterDelay: 0)
    }
}
