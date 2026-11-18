public enum MenuBarState: Sendable, Equatable {
    case normal, paused, share

    public static func resolve(shareMode: Bool, paused: Bool) -> Self {
        shareMode ? .share : (paused ? .paused : .normal)
    }
}
