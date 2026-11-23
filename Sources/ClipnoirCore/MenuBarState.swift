public enum MenuBarState: Sendable, Equatable {
    case normal, paused, share, sharePaused

    public static func resolve(shareMode: Bool, paused: Bool) -> Self {
        switch (shareMode, paused) {
        case (false, false): .normal
        case (false, true): .paused
        case (true, false): .share
        case (true, true): .sharePaused
        }
    }
}
