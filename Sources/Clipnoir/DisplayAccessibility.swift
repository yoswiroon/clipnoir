import AppKit
import Observation

@MainActor @Observable
final class DisplayAccessibility: NSObject {
    static let shared = DisplayAccessibility()

    private(set) var reduceTransparency = false
    private(set) var increaseContrast = false
    private(set) var reduceMotion = false
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private var fixture = PanelDevOptions()

    private override init() {
        super.init()
        refresh()
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(displayOptionsChanged),
            name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    func simulate(_ options: PanelDevOptions) {
        fixture = options
        refresh()
    }

    func appearance(dark: Bool) -> NSAppearance? {
        // An explicit fixture theme otherwise overrides the system's high-contrast appearance.
        if increaseContrast { return NSAppearance(named: dark ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua) }
        return NSAppearance(named: dark ? .darkAqua : .aqua)
    }

    @objc private nonisolated func displayOptionsChanged() {
        Task { @MainActor [weak self] in self?.refresh() }
    }

    private func refresh() {
        let workspace = NSWorkspace.shared
        let transparency = fixture.simulateReduceTransparency || workspace.accessibilityDisplayShouldReduceTransparency
        let contrast = fixture.simulateIncreaseContrast || workspace.accessibilityDisplayShouldIncreaseContrast
        let motion = fixture.simulateReduceMotion || workspace.accessibilityDisplayShouldReduceMotion
        guard transparency != reduceTransparency || contrast != increaseContrast || motion != reduceMotion else { return }
        reduceTransparency = transparency
        increaseContrast = contrast
        reduceMotion = motion
        onChange?()
    }
}
