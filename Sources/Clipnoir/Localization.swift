import ClipnoirCore
import Foundation

struct L10n: Sendable {
    enum Language: String, CaseIterable, Sendable {
        case english = "en"
        case thai = "th"
    }

    static let resources: Bundle = Bundle.main.localizations.contains(Language.thai.rawValue) ? .main : .module
    static let current: L10n = {
        let arguments = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
        let override = (arguments["AppleLanguages"] as? [String])?.first.flatMap(Language.init(rawValue:))
        let preferred = resources.preferredLocalizations.first.flatMap(Language.init(rawValue:))
        return L10n(override ?? preferred ?? .english)
    }()

    let language: Language
    let bundle: Bundle
    let locale: Locale

    init(_ language: Language) {
        self.language = language
        bundle = Self.resources.url(forResource: language.rawValue, withExtension: "lproj")
            .flatMap(Bundle.init(url:)) ?? Self.resources
        let system = Locale.current
        locale = system.language.languageCode?.identifier == language.rawValue
            ? system : Locale(identifier: language.rawValue)
    }

    static func useFixtureLanguage(_ language: Language) {
        let defaults = UserDefaults.standard
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleLanguages"] = [language.rawValue]
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }

    static func text(_ key: String.LocalizationValue, comment: StaticString) -> String {
        current.resolve(key, comment: comment)
    }

    func resolve(_ key: String.LocalizationValue, comment: StaticString) -> String {
        String(localized: key, bundle: bundle, locale: locale, comment: comment)
    }

    func shareSummary(secretCount: Int) -> String {
        resolve("Share mode · previews hidden · \(secretCount) secrets", comment: "Share strip and the total number of secrets")
    }

    func accessibilityKind(_ kind: ClipKind) -> String {
        switch kind {
        case .text: resolve("Text", comment: "Text row kind")
        case .image: resolve("Image", comment: "Image row kind")
        case .file: resolve("File", comment: "File row kind")
        }
    }

    func accessibilitySecret(_ mask: RowAccessibilityText.SecretMask) -> String {
        switch mask {
        case .text(let characters): resolve("Secret, \(characters) characters", comment: "VoiceOver description of a masked text row")
        case .image: resolve("Secret, image", comment: "VoiceOver description of a masked image row")
        case .files(let count?): resolve("Secret, \(count) files", comment: "VoiceOver description of a masked file row with a known file count")
        case .files(nil): resolve("Secret, files", comment: "VoiceOver description of a masked file row with an unknown file count")
        }
    }

    func accessibilityPin(_ index: Int?) -> String {
        if let index, (1...9).contains(index) {
            return resolve("Pinned, ⌘\(index)", comment: "VoiceOver description of a pin and its shortcut")
        }
        return resolve("Pinned", comment: "VoiceOver description of a pin without a shortcut")
    }

    func accessibilityImage(dimensions: String) -> String {
        if dimensions.isEmpty { return accessibilityKind(.image) }
        return resolve("Image, \(dimensions)", comment: "VoiceOver image kind and pixel dimensions")
    }

    func accessibilityFilter(_ name: String, results: Int) -> String {
        resolve("\(name), \(results) results", comment: "VoiceOver history filter and result count")
    }

    func accessibilityFooterHint(_ action: String, key: String) -> String {
        let shortcut: String
        switch key {
        case "↩": shortcut = resolve("Return", comment: "Spoken Return key")
        case "⌘↩": shortcut = resolve("Command Return", comment: "Spoken Copy shortcut")
        case "⌘Y": shortcut = resolve("Command Y", comment: "Spoken Reveal shortcut")
        case "⇧↩": shortcut = resolve("Shift Return", comment: "Spoken Plain Text shortcut")
        case "⌥S": shortcut = resolve("Option S", comment: "Spoken Mark Secret or Unmark Secret shortcut")
        case "⌥P": shortcut = resolve("Option P", comment: "Spoken Pin or Unpin shortcut")
        default: return action
        }
        return "\(action), \(shortcut)"
    }

    func mask(for entry: IndexEntry) -> String {
        switch entry.kind {
        case .text:
            resolve("•••• · \(entry.charCount) characters", comment: "Masked text secret and its character count")
        case .image:
            resolve("•••• · Image", comment: "Masked image secret")
        case .file:
            if let count = entry.fileCount {
                resolve("•••• · \(count) files", comment: "Masked file secret and its file count")
            } else {
                resolve("•••• · Files", comment: "Masked legacy file secret with unavailable count")
            }
        }
    }

    func relative(_ time: RelativeTime) -> String {
        switch time {
        case .now: resolve("now", comment: "Less than one minute ago")
        case .minutes(let n): resolve("\(n) min", comment: "Minutes ago")
        case .hours(let n): resolve("\(n) h", comment: "Hours ago")
        case .days(let n): resolve("\(n) d", comment: "Days ago")
        case .date(let date): date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale))
        }
    }

    func accessibilityRelative(_ time: RelativeTime) -> String {
        switch time {
        case .now: resolve("just now", comment: "VoiceOver time for an item less than one minute old")
        case .minutes(let n): resolve("\(n) minutes ago", comment: "VoiceOver relative time in minutes")
        case .hours(let n): resolve("\(n) hours ago", comment: "VoiceOver relative time in hours")
        case .days(let n): resolve("\(n) days ago", comment: "VoiceOver relative time in days")
        case .date(let date): date.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: locale))
        }
    }

    func size(_ bytes: Int64) -> String {
        switch PanelSizeUnit(byteCount: bytes) {
        case .bytes:
            resolve("\(bytes.formatted(.number.locale(locale))) B", comment: "Short byte size below one kilobyte")
        case .formattedFileSize:
            byteCount(bytes, style: .file)
        }
    }

    func byteCount(_ bytes: Int64, style: ByteCountFormatter.CountStyle) -> String {
        if locale == .current {
            return ByteCountFormatter.string(fromByteCount: bytes, countStyle: style)
        }
        // File sizes and storage use decimal units in the panel and Settings.
        return bytes.formatted(.byteCount(style: style == .file ? .file : .decimal).locale(locale))
    }
}
