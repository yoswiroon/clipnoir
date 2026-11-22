public enum RowAccessibilityText {
    public enum SecretMask: Equatable, Sendable {
        case text(characters: Int)
        case image
        case files(count: Int?)
    }

    /// Localized fragments are supplied by the client. Content is evaluated only when it can be spoken.
    public static func label(for entry: IndexEntry, pinIndex: Int?, isRevealed: Bool, shareMode: Bool,
                             relativeTime: String, appName: String, content: @autoclosure () -> String,
                             kindName: (ClipKind) -> String, secretText: (SecretMask) -> String,
                             pinText: (Int?) -> String) -> String {
        if shareMode {
            return joined([kindName(entry.kind), entry.label, appName, relativeTime])
        }
        let description: String
        if entry.isSecret, !isRevealed {
            let mask: SecretMask = switch entry.kind {
            case .text: .text(characters: entry.charCount)
            case .image: .image
            case .file: .files(count: entry.fileCount)
            }
            description = secretText(mask)
        } else {
            let value = content()
            description = entry.kind == .text ? firstLine(value) : value
        }
        return joined([entry.label, description.isEmpty ? kindName(entry.kind) : description, appName,
                       relativeTime, entry.isPinned ? pinText(pinIndex) : nil])
    }

    static func firstLine(_ text: String) -> String {
        let first = text.split(maxSplits: 1, whereSeparator: \.isNewline).first ?? ""
        return first.prefix(200).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func joined(_ parts: [String?]) -> String {
        parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}
