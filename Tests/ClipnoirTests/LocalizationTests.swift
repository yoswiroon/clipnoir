import ClipnoirCore
import Foundation
import Testing
@testable import Clipnoir

@Test func bothLocalizationsCoverTheSameKeys() throws {
    let english = try Catalog(.english)
    let thai = try Catalog(.thai)
    #expect(Set(english.strings.keys) == Set(thai.strings.keys))
    #expect(Set(english.plurals.keys) == Set(thai.plurals.keys))
    #expect(Set(thai.strings.keys).isDisjoint(with: thai.plurals.keys))

    let invariant = Set(["Clipnoir", "Spotlight", "Mission Control", "%lld.", "%@ (%@)"])
    for (key, value) in thai.strings {
        #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(key)")
        let hasThai = value.unicodeScalars.contains { (0x0E01...0x0E5B).contains($0.value) }
        #expect(invariant.contains(key) || (hasThai && value != english.strings[key]), "\(key)")
    }
    for (key, entry) in thai.plurals {
        #expect(entry.rule["one"] == nil, "\(key)")
        let value = try #require(entry.rule["other"])
        #expect(value.unicodeScalars.contains { (0x0E01...0x0E5B).contains($0.value) }, "\(key)")
    }
}

@Test(arguments: L10n.Language.allCases)
func localizationFormatsKeepTheirArgumentTypes(language: L10n.Language) throws {
    let catalog = try Catalog(language)
    for (key, value) in catalog.strings {
        #expect(try arguments(in: key) == arguments(in: value), "\(key)")
    }
    for (key, entry) in catalog.plurals {
        let valueType = try #require(entry.rule["NSStringFormatValueTypeKey"])
        #expect(entry.rule["NSStringFormatSpecTypeKey"] == "NSStringPluralRuleType", "\(key)")
        #expect(try arguments(in: key) == arguments(in: entry.format.replacingOccurrences(of: "#@count@", with: valueType)), "\(key)")
        let forms = language == .english ? ["one", "other"] : ["other"]
        for form in forms {
            let variant = try #require(entry.rule[form])
            let expected = [valueType]
            #expect(try arguments(in: variant) == expected, "\(key) [\(form)]")
        }
    }
}

@Test func localizedHistoryFormattingUsesTheSelectedLanguage() {
    let thai = L10n(.thai)
    let english = L10n(.english)
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    let entry = IndexEntry(id: ItemID(), kind: .text, createdAt: date, lastUsedAt: date, isSecret: true,
                           byteSize: 40, charCount: 40, label: nil, preview: "", searchText: "")
    #expect(thai.mask(for: entry) == "•••• · 40 ตัว")
    #expect(thai.relative(RelativeTime(date, now: date.addingTimeInterval(120))) == "2 นาที")
    #expect(thai.size(126) == "126 ไบต์")
    #expect(thai.relative(.date(date)) != english.relative(.date(date)))
    #expect(thai.shareSummary(secretCount: 1) == "โหมดแชร์ · ซ่อนพรีวิว · ความลับ 1 รายการ")
    #expect(thai.shareSummary(secretCount: 3) == "โหมดแชร์ · ซ่อนพรีวิว · ความลับ 3 รายการ")
    #expect(english.shareSummary(secretCount: 1) == "Share mode · previews hidden · 1 secret")
    #expect(english.shareSummary(secretCount: 3) == "Share mode · previews hidden · 3 secrets")

    let size = "38 MB", items = 1, pins = 2
    #expect(thai.resolve("\(size) of 1 GB · \(items) items · \(pins) pinned", comment: "Storage summary")
        == "38 MB จาก 1 GB · 1 รายการ · ปักหมุด 2 รายการ")
    #expect(english.resolve("\(size) of 1 GB · \(items) items · \(pins) pinned", comment: "Storage summary")
        == "38 MB of 1 GB · 1 item · 2 pinned")

    let shortcut = "⌘Space", owner = "Spotlight"
    #expect(thai.resolve("\(shortcut) is used by \(owner). Shortcut not changed.", comment: "Shortcut conflict")
        == "Spotlight ใช้ ⌘Space อยู่แล้ว จึงไม่ได้เปลี่ยนปุ่มลัด")
}

@Test func languageOverrideBelongsToScreenshotFixtures() {
    for fixture in ["--show-panel", "--show-settings", "--show-first-run"] {
        for language in L10n.Language.allCases {
            #expect(PanelDevOptions.parse([fixture, "--language", language.rawValue])?.language == language)
        }
        #expect(PanelDevOptions.parse([fixture, "--language", "fr"]) == nil)
        #expect(PanelDevOptions.parse([fixture, "--language"]) == nil)
        #expect(PanelDevOptions.parse([fixture, "--language", "th", "--language", "en"]) == nil)
    }
    #expect(PanelDevOptions.parse(["--language", "th"]) == nil)
    #expect(PanelDevOptions.parse(["--show-panel"])?.language == nil)
}

@Test func updateConsentAndMenuCopyAreLocalized() throws {
    let english = try Catalog(.english)
    let thai = try Catalog(.thai)
    let version = "9.9.9"
    #expect(english.strings["Only asks GitHub for the latest version."] == "Only asks GitHub for the latest version.")
    #expect(thai.strings["Only asks GitHub for the latest version."] == "ถาม GitHub แค่ว่ารุ่นล่าสุดคือรุ่นไหน")
    #expect(L10n(.english).resolve("Update Available: \(version)…", comment: "") == "Update Available: 9.9.9…")
    #expect(L10n(.thai).resolve("Update Available: \(version)…", comment: "") == "มีอัปเดต: 9.9.9…")
    #expect(L10n(.english).resolve("Update to \(version)…", comment: "") == "Update to 9.9.9…")
    #expect(L10n(.thai).resolve("Update to \(version)…", comment: "") == "อัปเดตเป็นรุ่น 9.9.9…")
    #expect(L10n(.english).resolve("Clipnoir \(version) is available", comment: "") == "Clipnoir 9.9.9 is available")
    #expect(L10n(.thai).resolve("Clipnoir \(version) is available", comment: "") == "Clipnoir รุ่น 9.9.9 พร้อมให้อัปเดต")
}

@Test func footerHintsSpeakCommandsAndTheirKeys() {
    let english = L10n(.english)
    let thai = L10n(.thai)
    #expect(english.accessibilityFooterHint(english.resolve("Plain Text", comment: ""), key: "⇧↩") == "Plain Text, Shift Return")
    #expect(english.accessibilityFooterHint("Paste", key: "↩") == "Paste, Return")
    #expect(english.accessibilityFooterHint("Copy", key: "⌘↩") == "Copy, Command Return")
    #expect(english.accessibilityFooterHint("Reveal", key: "⌘Y") == "Reveal, Command Y")
    #expect(english.accessibilityFooterHint("Unpin", key: "⌥P") == "Unpin, Option P")
    #expect(thai.accessibilityFooterHint(thai.resolve("Plain Text", comment: ""), key: "⇧↩") == "ข้อความล้วน, Shift กับ Return")
}

@Test func accessibilityCountsUseBothLocalizations() {
    let english = L10n(.english), thai = L10n(.thai)
    #expect(english.accessibilitySecret(.text(characters: 1)) == "Secret, 1 character")
    #expect(english.accessibilitySecret(.text(characters: 2)) == "Secret, 2 characters")
    #expect(thai.accessibilitySecret(.text(characters: 2)) == "ความลับ 2 ตัว")
    #expect(english.accessibilitySecret(.image) == "Secret, image")
    #expect(thai.accessibilitySecret(.image) == "ความลับ รูปภาพ")
    #expect(english.accessibilitySecret(.files(count: 1)) == "Secret, 1 file")
    #expect(english.accessibilitySecret(.files(count: 2)) == "Secret, 2 files")
    #expect(thai.accessibilitySecret(.files(count: 2)) == "ความลับ 2 ไฟล์")
    #expect(english.accessibilitySecret(.files(count: nil)) == "Secret, files")
    #expect(thai.accessibilitySecret(.files(count: nil)) == "ความลับ ไฟล์")
    #expect(english.accessibilityFilter("Files", results: 1) == "Files, 1 result")
    #expect(english.accessibilityFilter("Files", results: 0) == "Files, 0 results")
    #expect(thai.accessibilityFilter("ไฟล์", results: 2) == "ไฟล์ พบ 2 รายการ")
    #expect(english.accessibilityPin(9) == "Pinned, ⌘9")
    #expect(english.accessibilityPin(10) == "Pinned")
    #expect(thai.accessibilityPin(1) == "ปักหมุด, ⌘1")
}

@Test func accessibilityRelativeTimeUsesFullWordsAndDates() {
    let english = L10n(.english), thai = L10n(.thai)
    let fixtures: [(RelativeTime, String, String)] = [
        (.now, "just now", "เมื่อสักครู่"),
        (.minutes(1), "1 minute ago", "1 นาทีที่แล้ว"),
        (.minutes(19), "19 minutes ago", "19 นาทีที่แล้ว"),
        (.hours(1), "1 hour ago", "1 ชั่วโมงที่แล้ว"),
        (.hours(3), "3 hours ago", "3 ชั่วโมงที่แล้ว"),
        (.days(1), "1 day ago", "1 วันที่แล้ว"),
        (.days(2), "2 days ago", "2 วันที่แล้ว")
    ]
    for (time, en, th) in fixtures {
        #expect(english.accessibilityRelative(time) == en)
        #expect(thai.accessibilityRelative(time) == th)
    }
    let date = Date(timeIntervalSince1970: 1_800_000_000)
    for l10n in [english, thai] {
        let spoken = l10n.accessibilityRelative(.date(date))
        #expect(spoken == date.formatted(Date.FormatStyle(date: .complete, time: .omitted, locale: l10n.locale)))
        #expect(spoken != l10n.relative(.date(date)))
    }
    #expect(english.relative(.minutes(19)) == "19 min")
    #expect(thai.relative(.hours(3)) == "3 ชม.")
}

private struct Catalog {
    struct Plural {
        let format: String
        let rule: [String: String]
    }

    let strings: [String: String]
    let plurals: [String: Plural]

    init(_ language: L10n.Language) throws {
        let bundle = L10n(language).bundle
        func plist(_ ext: String) throws -> Any {
            let url = try #require(bundle.url(forResource: "Localizable", withExtension: ext))
            return try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil)
        }
        strings = try #require(try plist("strings") as? [String: String])
        let entries = try #require(try plist("stringsdict") as? [String: [String: Any]])
        plurals = try entries.mapValues { entry in
            let format = try #require(entry["NSStringLocalizedFormatKey"] as? String)
            let rule = try #require(entry["count"] as? [String: String])
            return Plural(format: format, rule: rule)
        }
    }
}

private func arguments(in format: String) throws -> [String] {
    let pattern = /%(?:(\d+)\$)?(@|lld)/
    let matches = format.matches(of: pattern)
    let remainder = format.replacing(pattern, with: "")
    #expect(!remainder.contains("%"), "\(format)")
    let positions = try matches.enumerated().map { index, match in
        let position = try #require(match.1.map { Int($0) } ?? index + 1)
        return (position, String(match.2))
    }.sorted { $0.0 < $1.0 }
    #expect(positions.map(\.0) == Array(1..<(positions.count + 1)), "\(format)")
    return positions.map(\.1)
}
