public enum HistoryFailure: Sendable, Equatable {
    case keyLost, keyWrong, newerVersion, unreadable

    public init(_ error: any Error) {
        switch error as? HistoryStoreError {
        case .keyMissing: self = .keyLost
        case .keyUnusable, .keyMismatch: self = .keyWrong
        case .unsupportedSchema: self = .newerVersion
        default: self = .unreadable
        }
    }

    public var offersReset: Bool { self != .unreadable }
}
