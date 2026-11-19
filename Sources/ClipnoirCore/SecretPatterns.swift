import Foundation

public enum SecretPatterns {
    static let characterLimit = 4_000

    private static let credentials = [
        #"(?<![\w-])sk-(?:proj-[A-Za-z0-9_-]{40,}|(?!ant-|proj-)[A-Za-z0-9]{48})(?![\w-])"#,
        #"(?<![\w-])sk-ant-(?:api[0-9]{2}-|admin[0-9]{2}-)?[A-Za-z0-9_-]{40,}(?![\w-])"#,
        #"\b(?:gh[posu]_[A-Za-z0-9]{36}|ghr_[A-Za-z0-9]{36}(?:[A-Za-z0-9]{40})?|github_pat_[A-Za-z0-9_]{82})\b"#,
        #"\b(?:A3T[A-Z0-9]|AKIA|ASIA|ABIA|ACCA)[A-Z0-9]{16}\b"#,
        #"(?<![\w.-])eyJ[A-Za-z0-9_-]*\.eyJ[A-Za-z0-9_-]*\.[A-Za-z0-9_-]+(?![\w.-])"#,
        #"(?<!-)-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----(?!-)"#,
        #"(?i)(?<![\w+.-])(?:postgres(?:ql)?|mysql|mongodb(?:\+srv)?|rediss?|amqps?)://[^:@/?#\s<>"']+:[^@/?#\s<>"']+@(?:\[[0-9a-f:.]+\]|[a-z0-9][a-z0-9.-]*)(?![\w.@-])"#
    ].map { try! NSRegularExpression(pattern: $0) }

    private static let environment = try! NSRegularExpression(
        pattern: #"(?im)^[ \t]*(?:export[ \t]+)?(?=[A-Z0-9_]*(?:SECRET|TOKEN|PASSWORD|PASSWD|API_KEY|PRIVATE_KEY))[A-Z_][A-Z0-9_]*[ \t]*[=:][ \t]*([^\r\n]*)$"#
    )
    private static let placeholders: Set<String> = [
        "", "changeme", "change-me", "change_me", "replace-me", "replace_me", "placeholder",
        "example", "your-token", "your_token", "your-password", "your_password",
        "your-api-key", "your_api_key", "null", "none"
    ]

    public static func matches(_ text: String, kind: ClipKind) -> Bool {
        guard kind == .text else { return false }
        let prefix = String(text.prefix(characterLimit))
        let range = NSRange(prefix.startIndex..., in: prefix)
        if credentials.contains(where: { $0.firstMatch(in: prefix, range: range) != nil }) { return true }
        return environment.matches(in: prefix, range: range).contains { match in
            guard let value = Range(match.range(at: 1), in: prefix) else { return false }
            return isValue(prefix[value])
        }
    }

    private static func isValue(_ raw: Substring) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") { return false }
        let value: String
        if let quote = trimmed.first, quote == "\"" || quote == "'" {
            // A quoted value can contain spaces and literal #. Ignore a comment after its closing quote.
            let quoted = trimmed.dropFirst()
            var escaped = false
            guard let end = quoted.firstIndex(where: { character in
                if escaped { escaped = false; return false }
                if character == "\\" { escaped = true; return false }
                return character == quote
            }) else { return false }
            let remainder = quoted[quoted.index(after: end)...].trimmingCharacters(in: .whitespaces)
            guard remainder.isEmpty || remainder.hasPrefix("#") else { return false }
            value = quoted[..<end].trimmingCharacters(in: .whitespaces)
        } else {
            // In an unquoted value, # starts a comment only when preceded by whitespace.
            let comment = trimmed.indices.dropFirst().first { trimmed[$0] == "#" && trimmed[trimmed.index(before: $0)].isWhitespace }
            value = (comment.map { trimmed[..<$0] } ?? trimmed[...]).trimmingCharacters(in: .whitespaces)
        }
        if value.hasPrefix("<"), value.hasSuffix(">") { return false }
        if value.hasPrefix("${"), value.hasSuffix("}") { return false }
        if value.hasPrefix("$"), value.dropFirst().allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }) {
            return false
        }
        return !placeholders.contains(value.lowercased())
    }
}
