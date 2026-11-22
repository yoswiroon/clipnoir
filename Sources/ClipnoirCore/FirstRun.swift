public enum FirstRunDecision: Equatable {
    case show, markCompleted, none

    public static func decide(hasCompletionKey: Bool, storeExisted: Bool, createdEmptyStore: Bool) -> Self {
        if hasCompletionKey { return .none }
        if storeExisted { return .markCompleted }
        return createdEmptyStore ? .show : .none
    }
}

public struct FirstRunFlow: Equatable {
    public struct Choices: Equatable {
        public let openAtLogin: Bool
        public let checkForUpdates: Bool
    }

    public enum Permission: Equatable { case waiting, granted, troubleshooting }
    public enum Step: Equatable {
        case welcome
        case accessibility(Permission)
        case ready(copyOnly: Bool, noticed: Bool)

        public var number: Int {
            switch self {
            case .welcome: 1
            case .accessibility: 2
            case .ready: 3
            }
        }
    }

    public private(set) var step: Step
    public var openAtLogin = true
    public var checkForUpdates: Bool
    private var finished = false
    private enum SettingsVisit: Equatable { case idle, opened, visited, returned(ContinuousClock.Instant) }
    private var settingsVisit = SettingsVisit.idle
    public init(step: Step = .welcome, checkForUpdates: Bool = true) {
        self.step = step
        self.checkForUpdates = checkForUpdates
    }

    public mutating func continueForward(trusted: Bool) {
        switch step {
        case .welcome: enterAccessibility(trusted: trusted)
        case .accessibility(.granted): step = .ready(copyOnly: !trusted, noticed: false)
        default: break
        }
    }

    public mutating func back(trusted: Bool) {
        switch step {
        case .welcome: break
        case .accessibility: step = .welcome
        case .ready: enterAccessibility(trusted: trusted)
        }
    }

    public mutating func skipPermission() {
        switch step {
        case .accessibility(.waiting), .accessibility(.troubleshooting):
            step = .ready(copyOnly: true, noticed: false)
        default: break
        }
    }

    private mutating func enterAccessibility(trusted: Bool) {
        settingsVisit = .idle
        step = .accessibility(trusted ? .granted : .waiting)
    }

    public mutating func openedSystemSettings() {
        guard case .accessibility = step else { return }
        settingsVisit = .opened
    }

    public mutating func visitedSystemSettings() {
        guard settingsVisit == .opened, case .accessibility = step else { return }
        settingsVisit = .visited
    }

    public mutating func returnedToWindow(at time: ContinuousClock.Instant) {
        if settingsVisit == .visited { settingsVisit = .returned(time) }
    }

    public mutating func leftWindow() {
        if case .returned = settingsVisit { settingsVisit = .visited }
    }

    public mutating func checkPermission(trusted: Bool, now: ContinuousClock.Instant) {
        guard case .accessibility(let permission) = step else { return }
        if trusted {
            enterAccessibility(trusted: true)
            return
        }
        if permission == .granted { step = .accessibility(.waiting) }
        guard case .returned(let start) = settingsVisit else { return }
        // Give the OS three seconds of continuous time back in the key window
        // to publish the grant before suggesting removal of a stale entry.
        if start.duration(to: now) >= .seconds(3) { step = .accessibility(.troubleshooting) }
    }

    public mutating func panelOpened() {
        guard case .ready(let copyOnly, false) = step else { return }
        step = .ready(copyOnly: copyOnly, noticed: true)
    }

    /// Only the Ready button saves the choices.
    public mutating func finish() -> Choices? {
        guard !finished, case .ready = step else { return nil }
        finished = true
        return Choices(openAtLogin: openAtLogin, checkForUpdates: checkForUpdates)
    }
}
