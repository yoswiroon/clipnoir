import AppKit

@MainActor
enum AccessibilityAnnouncement {
    static func post(_ message: @autoclosure () -> String?, in window: NSWindow) {
        guard window.isVisible, NSWorkspace.shared.isVoiceOverEnabled, let message = message() else { return }
        NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }
}
