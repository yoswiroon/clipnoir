public struct PreviewItem: Identifiable, Equatable, Sendable {
    public enum Kind: String, Sendable { case text, image, file }
    public let id: Int
    public let preview: String
    public let kind: Kind

    public init(id: Int, preview: String, kind: Kind) {
        self.id = id
        self.preview = preview
        self.kind = kind
    }

    /// Deterministic synthetic fixtures only; never reads the clipboard.
    public static func fakeItems(count: Int) -> [Self] {
        guard count > 0 else { return [] }
        let samples = ["Project notes", "Meeting agenda", "สวัสดี", "บันทึกการประชุม", "Example snippet"]
        return (0..<count).map { Self(id: $0, preview: "\(samples[$0 % samples.count]) · \($0 + 1)", kind: .text) }
    }
}
