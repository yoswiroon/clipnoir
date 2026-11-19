public enum HistoryFailure: Sendable, Equatable {
    case keyLost, keyUnavailable, keyWrong, newerVersion, unreadable

    public init(_ error: any Error) {
        switch error as? HistoryStoreError {
        case .keyMissing: self = .keyLost
        case .keyUnavailable: self = .keyUnavailable
        case .keyUnusable, .keyMismatch: self = .keyWrong
        case .unsupportedSchema: self = .newerVersion
        default: self = .unreadable
        }
    }

    public var offersReset: Bool {
        switch self {
        case .keyLost, .keyWrong, .newerVersion: true
        case .keyUnavailable, .unreadable: false
        }
    }
}
