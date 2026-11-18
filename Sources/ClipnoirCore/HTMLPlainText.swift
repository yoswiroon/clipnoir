import Foundation

/// A small, non-rendering HTML text extractor for clipboard preview and search.
/// It never loads resources or invokes a browser/HTML rendering engine.
public enum HTMLPlainText {
    public static func extract(_ html: String) -> String {
        func replacing(_ input: String, pattern: String, transform: (String) -> String) -> String {
            let regex = try! NSRegularExpression(pattern: pattern)
            let matches = regex.matches(in: input, range: NSRange(input.startIndex..., in: input))
            var output = ""
            var cursor = input.startIndex
            for match in matches {
                guard let range = Range(match.range, in: input) else { continue }
                output += input[cursor..<range.lowerBound]
                output += transform(String(input[range]))
                cursor = range.upperBound
            }
            output += input[cursor...]
            return output
        }
        let withoutBlocks = replacing(html, pattern: #"(?is)<(script|style)\b[^>]*>.*?(?:</\1\s*>|\z)"#) { _ in "" }
        // Require a tag name directly after '<' or '</', preserving stray '<' text.
        // Quoted attribute values may contain '>' without ending the tag.
        let withoutTags = replacing(withoutBlocks,
            pattern: #"(?s)<!--.*?-->|<![^>]*>|</?[A-Za-z][A-Za-z0-9:-]*(?:\s+(?:[^<>"']|"[^"]*"|'[^']*')*)?\s*/?>"#) { tag in
            let lower = tag.lowercased()
            let name = lower.dropFirst().prefix { $0.isLetter || $0.isNumber || $0 == "/" }
            return ["br", "br/", "/p", "/div", "/li", "/tr", "/h1", "/h2", "/h3", "/h4", "/h5", "/h6"].contains(String(name)) ? "\n" : ""
        }
        let named = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": "\u{00A0}"]
        let decoded = replacing(withoutTags, pattern: #"&(?:amp|lt|gt|quot|nbsp|#[0-9]+|#[xX][0-9a-fA-F]+);"#) { entity in
            if let value = named[entity] { return value }
            let digits = entity.dropFirst(2).dropLast()
            let hex = digits.first == "x" || digits.first == "X"
            guard let value = UInt32(hex ? String(digits.dropFirst()) : String(digits), radix: hex ? 16 : 10),
                  let scalar = UnicodeScalar(value) else { return entity }
            return String(scalar)
        }
        return decoded.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
