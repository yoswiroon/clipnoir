import Foundation

public struct PastePlan: Sendable, Equatable {
    public enum Mode: Sendable { case normal, plainText }
    public enum Failure: Error { case missingRepresentation, invalidFiles }
    public let items: [[Representation]]
    public let isSecret: Bool

    public init(kind: ClipKind, representations: [Representation], mode: Mode, isSecret: Bool = false) throws {
        self.isSecret = isSecret
        func representation(_ type: String) throws -> Representation {
            guard let rep = representations.first(where: { $0.type == type }) else { throw Failure.missingRepresentation }
            return rep
        }
        var result: [[Representation]]
        switch kind {
        case .text:
            guard !representations.isEmpty else { throw Failure.missingRepresentation }
            result = [mode == .plainText ? [try representation(CapturePolicy.plainType)] : representations]
        case .image: result = [[try representation("public.png")]]
        case .file:
            let urls = try Self.fileURLs(try representation(CapturePolicy.fileType).data)
            if mode == .plainText {
                result = [[Representation(type: CapturePolicy.plainType, data: Data(urls.map(\.path).joined(separator: "\n").utf8))]]
            } else {
                result = urls.map { [Representation(type: "public.file-url", data: Data($0.absoluteString.utf8))] }
            }
        }
        result[0].removeAll { $0.type == CaptureMarkers.origin || CaptureMarkers.concealed.contains($0.type) }
        result[0].append(Representation(type: CaptureMarkers.origin, data: Data()))
        if isSecret { result[0].append(Representation(type: CaptureMarkers.concealedType, data: Data())) }
        items = result
    }
    public static func fileURLs(_ data: Data) throws -> [URL] {
        guard let text = String(data: data, encoding: .utf8), !text.isEmpty else { throw Failure.invalidFiles }
        return try text.components(separatedBy: "\n").map {
            guard let url = URL(string: $0), url.isFileURL, !url.path.isEmpty else { throw Failure.invalidFiles }
            return url
        }
    }
}

public enum PanelPolicy {
    public static func isCodeLike(_ text: String) -> Bool {
        text.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*://\S|^(SELECT|INSERT|UPDATE|DELETE|WITH)(\s|$)"#,
                   options: [.regularExpression, .caseInsensitive]) != nil
    }
}

public struct PanelAuthenticationFocus: Sendable {
    public enum Front: String, Sendable { case same, clipnoir, system, other }
    public enum Disposition: String, Sendable { case kept, closed }

    private let previousApp: Int32?
    private let clipnoirApp: Int32

    public init(previousApp: Int32?, clipnoirApp: Int32) {
        self.previousApp = previousApp
        self.clipnoirApp = clipnoirApp
    }

    public func classify(afterApp: Int32?, isRegular: Bool, isSystemPrompt: Bool = false) -> Front {
        guard let afterApp else { return .system }
        if afterApp == clipnoirApp { return .clipnoir }
        if isSystemPrompt { return .system }
        if afterApp == previousApp { return .same }
        return isRegular ? .other : .system
    }

    public static func disposition(front: Front, closedDuringPrompt: Bool) -> Disposition {
        closedDuringPrompt || front == .other ? .closed : .kept
    }

    public struct Settling: Sendable {
        public static let limit: Duration = .milliseconds(500)
        private static let quietPeriod: Duration = .milliseconds(150)
        private var sawSystem = false
        private var keyed: (front: Front, since: Duration)?

        public init() {}

        public mutating func isSettled(front: Front, isKey: Bool, elapsed: Duration) -> Bool {
            if front == .other || elapsed >= Self.limit { return true }
            if front == .system { sawSystem = true }
            guard sawSystem, front != .system, isKey else { keyed = nil; return false }
            if let keyed, keyed.front == front { return elapsed - keyed.since >= Self.quietPeriod }
            keyed = (front, elapsed)
            return false
        }
    }
}

public enum RelativeTime: Equatable, Sendable {
    case now, minutes(Int), hours(Int), days(Int), date(Date)
    public init(_ date: Date, now: Date = Date()) {
        let elapsed = max(0, now.timeIntervalSince(date))
        switch elapsed {
        case ..<60: self = .now
        case ..<3600: self = .minutes(Int(elapsed / 60))
        case ..<86400: self = .hours(Int(elapsed / 3600))
        case ..<604800: self = .days(Int(elapsed / 86400))
        default: self = .date(date)
        }
    }
}
public extension SearchResults {
    var orderedItems: [IndexEntry] { pinned + history }
}

/// File-style units switch at decimal 1 KB. Localization stays in the app.
public enum PanelSizeUnit: Equatable, Sendable {
    case bytes, formattedFileSize
    public init(byteCount: Int64) { self = byteCount < 1_000 ? .bytes : .formattedFileSize }
}
