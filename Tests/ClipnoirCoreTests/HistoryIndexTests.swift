import Foundation
import Testing
import ClipnoirTestSupport
@testable import ClipnoirCore

private func entry(kind: ClipKind = .text, used: Double = 0, pin: Int? = nil, secret: Bool = false,
                   label: String? = nil, preview: String = "", search: String = "", app: String? = nil) -> IndexEntry {
    IndexEntry(id: ItemID(), kind: kind, createdAt: date(0), lastUsedAt: date(used), sourceApp: SourceApp(name: app),
        isPinned: pin != nil, pinOrder: pin, isSecret: secret, byteSize: 0, charCount: search.count,
        label: label, preview: preview, searchText: search)
}
@Test func indexOrderUpdatesAndFilterCycle() {
    let p1 = entry(used: 9, pin: 1)
    let p0 = entry(used: 1, pin: 0)
    let old = entry(used: 2)
    let recent = entry(used: 3)
    var index = HistoryIndex(entries: [old, p1, recent, p0])
    expectSafe(index.results().pinned.map(\.id) == [p0.id, p1.id])
    expectSafe(index.results().history.map(\.id) == [recent.id, old.id])
    var updated = old; updated.lastUsedAt = date(10)
    index.update(updated)
    expectSafe(index.results().history.first?.id == old.id)
    let added = entry(used: 11)
    index.apply(AddResult(entry: added, prunedIDs: [old.id]))
    expectSafe(index.results().history.map(\.id) == [added.id, recent.id])
    index.remove([recent.id])
    expectSafe(index.results().history.count == 1)
    var filter = TypeFilter.all
    for expected in [TypeFilter.text, .images, .files, .secrets, .all] {
        filter = filter.next; expectSafe(filter == expected)
    }
    for expected in [TypeFilter.secrets, .files, .images, .text, .all] {
        filter = filter.previous; expectSafe(filter == expected)
    }
}
@Test func kindsAndSecretsIntersectSearch() {
    let entries = ClipKind.allTestKinds.flatMap { kind in
        [entry(kind: kind, secret: false, label: "match"), entry(kind: kind, secret: true, label: "match")]
    }
    let index = HistoryIndex(entries: entries)
    expectSafe(index.results(filter: .all).history.count == 6)
    for (filter, kind) in [(TypeFilter.text, ClipKind.text), (.images, .image), (.files, .file)] {
        let result = index.results(query: "MATCH", filter: filter).history
        expectSafe(result.count == 2)
        expectSafe(result.allSatisfy { $0.kind == kind })
        expectSafe(result.filter(\.isSecret).count == 1)
    }
    expectSafe(index.results(filter: .secrets).history.count == 3)
    expectSafe(index.results(query: "absent", filter: .secrets).history.isEmpty)
}
private extension ClipKind {
    static var allTestKinds: [Self] { [.text, .image, .file] }
}
@Test func englishThaiLabelsAppsAndSecretSearch() {
    let text = entry(preview: "Hello World", search: "ภาษาไทย ก่า café", app: "Notes")
    let secret = entry(secret: true, label: "Server", preview: "hidden-preview", search: "hidden-content", app: "Vault")
    let index = HistoryIndex(entries: [text, secret])
    for query in ["hello", "WORLD", "ภาษา", "ไทย", "ก่า", "café", "notes", "  hello\n"] {
        expectSafe(index.results(query: query).history.map(\.id) == [text.id])
    }
    for query in ["กา", "ก้า", "cafe", "hidden-preview", "hidden-content"] {
        expectSafe(index.results(query: query).history.isEmpty)
    }
    expectSafe(index.entry(for: secret.id)?.preview.isEmpty == true)
    expectSafe(index.entry(for: secret.id)?.searchText.isEmpty == true)
    expectSafe(index.results(filter: .secrets).history.map(\.id) == [secret.id])
    for query in ["server", "VAULT"] {
        expectSafe(index.results(query: query).history.map(\.id) == [secret.id])
    }
    expectSafe(index.results(query: " \n\t ").history.count == 2)
}
@Test func thaiTypingAndCanonicalEquivalence() {
    for (text, query) in [("ที่ประชุม", "ที"), ("กี่โมง", "ก"), ("ไม่", "ไม"),
                          ("Hello", "hEL"), ("é", "e\u{0301}"), ("e\u{0301}", "é")] {
        let value = entry(search: text)
        let index = HistoryIndex(entries: [value])
        expectSafe(index.results(query: query).history.map(\.id) == [value.id])
    }
    let accented = HistoryIndex(entries: [entry(search: "café")])
    expectSafe(accented.results(query: "cafe").history.isEmpty)
}

@Test func shareModeSearchUsesOnlyLabelsAndAppsAcrossKinds() {
    let items = ClipKind.allTestKinds.map {
        entry(kind: $0, label: "ทีม", preview: "hidden-preview", search: "hidden-content", app: "Notes")
    }
    let secret = entry(pin: 0, secret: true, label: "ทีม", app: "Vault")
    let index = HistoryIndex(entries: items + [secret])
    expectSafe(index.secretCount == 1)
    for hidden in ["hidden-preview", "hidden-content"] {
        expectSafe(index.results(query: hidden).history.count == 3)
        expectSafe(index.results(query: hidden, metadataOnly: true).history.isEmpty)
    }
    expectSafe(index.results(query: "ที", metadataOnly: true).history.count == 3)
    expectSafe(index.results(query: "ที", metadataOnly: true).pinned.map(\.id) == [secret.id])
    expectSafe(index.results(query: "NOTES", filter: .images, metadataOnly: true).history.count == 1)
    expectSafe(index.results(query: "VAULT", metadataOnly: true).pinned.map(\.id) == [secret.id])
}

@Test func searchKeysStayWithinFieldsAndDiscardRawText() {
    let value = entry(preview: "prefix", search: "search-only", app: "suffix")
    let pinned = entry(pin: 0, search: "pinned-only")
    var index = HistoryIndex(entries: [value, pinned])
    expectSafe(index.results(query: "fixsuf").history.isEmpty)
    expectSafe(index.results(query: "fix\0search").history.isEmpty)
    expectSafe(index.results(query: "SEARCH-ONLY").history.map(\.id) == [value.id])
    expectSafe(index.results(query: "PINNED-ONLY").pinned.map(\.id) == [pinned.id])
    expectSafe(index.results().history.allSatisfy { $0.searchText.isEmpty })
    expectSafe(index.results().pinned.allSatisfy { $0.searchText.isEmpty })
    // Exercise the adjacent preview/app boundary, with no intervening content.
    let adjacent = HistoryIndex(entries: [entry(preview: "prefix", app: "suffix")])
    expectSafe(adjacent.results(query: "fixsuf").history.isEmpty)
    expectSafe(adjacent.results(query: "fix\0\0suf").history.isEmpty)

    var updated = value
    updated.searchText = "replacement"
    index.update(updated)
    expectSafe(index.results(query: "search-only").history.isEmpty)
    expectSafe(index.results(query: "REPLACEMENT").history.map(\.id) == [value.id])
    updated.isSecret = true
    updated.label = "secret-label"
    index.apply(AddResult(entry: updated, prunedIDs: []))
    expectSafe(index.results(query: "replacement").history.isEmpty)
    expectSafe(index.results(query: "prefix").history.isEmpty)
    expectSafe(index.results(query: "SECRET-LABEL").history.map(\.id) == [value.id])
    index.remove([value.id])
    expectSafe(index.results(query: "secret-label").history.isEmpty)
}

@Test func filterTimingCachedSearchKeys() {
    // Mixed English/Thai: exactly 4,000 Characters, 8,400 UTF-8 bytes per entry.
    let text = String(repeating: "ก", count: 2_200) + String(repeating: "a", count: 1_796) + "tail"
    for size in [500, 2_000] {
        let entries = (0..<size).map { entry(used: Double($0), search: text) }
        let index = HistoryIndex(entries: entries)
        let clock = ContinuousClock()
        var count = 0
        let duration = clock.measure { count = index.results(query: "TAIL").history.count }
        expectSafe(count == size)
        // Shared CI runners can pause the debug build long enough to exceed this budget.
        if size == 500 && !isRunningOnCI { expectSafe(duration < .milliseconds(50)) }
        // Numeric timing only; construction and normalization are outside the measurement.
        print("history_filter entries=\(size) characters=4000 bytes_per_entry=8400 elapsed=\(duration)")
    }
}
