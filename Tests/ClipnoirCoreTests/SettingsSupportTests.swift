import Foundation
import Testing
@testable import ClipnoirCore

@Test func shortcutsRoundTripPhysicalKeysAndIdentifyTheirOwner() throws {
    let share = try #require(ShortcutAction.shareMode.defaultBinding)
    let data = try JSONEncoder().encode(share)
    let decoded = try JSONDecoder().decode(ShortcutBinding.self, from: data)
    #expect(decoded == share)
    #expect(decoded.keyCode == 8)
    #expect(decoded.modifiers.glyphs == ["⌃", "⇧", "⌘"])
    #expect(decoded.keyGlyph() == "C")
    #expect(decoded.keyGlyph(layoutGlyph: "แ") == "แ")
    #expect(ShortcutBinding(keyCode: 49, modifiers: .command).keyGlyph() == "Space")
    let bareFunction = ShortcutBinding(keyCode: 122, modifiers: [])
    #expect(bareFunction.keyGlyph() == "F1")
    #expect(bareFunction.isRecordable)
    #expect(!ShortcutBinding(keyCode: 8, modifiers: .shift).isRecordable)
    #expect(ShortcutBinding(keyCode: 8, modifiers: .option).isRecordable)
    #expect(share.owner(in: [.shareMode: share], excluding: .openPanel) == .shareMode)
    #expect(share.owner(in: [.shareMode: share], excluding: .shareMode) == nil)
}

@Test func enabledSymbolicShortcutsComeFromThePhysicalCodeAndCocoaModifierMask() throws {
    let fixture = """
    <?xml version="1.0" encoding="UTF-8"?>
    <plist version="1.0"><dict><key>AppleSymbolicHotKeys</key><dict>
    <key>64</key><dict><key>enabled</key><true/><key>value</key><dict>
    <key>type</key><string>standard</string><key>parameters</key>
    <array><integer>32</integer><integer>49</integer><integer>1048576</integer></array></dict></dict>
    <key>65</key><dict><key>enabled</key><integer>0</integer><key>value</key><dict>
    <key>type</key><string>standard</string><key>parameters</key>
    <array><integer>32</integer><integer>49</integer><integer>1572864</integer></array></dict></dict>
    <key>76</key><dict><key>enabled</key><integer>1</integer><key>value</key><dict>
    <key>type</key><string>standard</string><key>parameters</key>
    <array><integer>65535</integer><integer>8</integer><integer>1966080</integer></array></dict></dict>
    <key>99</key><dict><key>enabled</key><true/><key>value</key><dict>
    <key>type</key><string>standard</string><key>parameters</key><array><integer>32</integer></array></dict></dict>
    </dict></dict></plist>
    """
    let propertyList = try PropertyListSerialization.propertyList(from: Data(fixture.utf8), format: nil)
    let plist = try #require(propertyList as? [String: Any])
    let enabled = SymbolicHotKeys.enabled(in: plist)
    #expect(enabled.count == 2)
    #expect(enabled[ShortcutBinding(keyCode: 49, modifiers: .command)] == 64)
    #expect(enabled[ShortcutBinding(keyCode: 8, modifiers: .supported)] == 76)
}

@Test func shortcutGlyphUsesTheLayoutForPrintableKeysAndNamesSpecialKeys() {
    let ansiY = ShortcutBinding(keyCode: 16, modifiers: .command)
    #expect(ansiY.keyGlyph(layoutGlyph: "Z") == "Z")
    #expect(ansiY.keyGlyph(layoutGlyph: "z") == "Z")
    #expect(ansiY.keyGlyph(layoutGlyph: nil) == "Y")
    #expect(ansiY.keyGlyph(layoutGlyph: "") == "Y")

    let specialKeys: [(UInt16, String)] = [(122, "F1"), (49, "Space"), (123, "←"), (124, "→"), (125, "↓"), (126, "↑")]
    for (code, name) in specialKeys {
        let binding = ShortcutBinding(keyCode: code, modifiers: [])
        #expect(binding.keyGlyph(layoutGlyph: "x") == name)
    }
}

@Test func comparesReleaseVersionsNumericallyAndHonorsPrereleases() throws {
    let earlier = try #require(ReleaseVersion("v1.9.9"))
    let later = try #require(ReleaseVersion("1.10.0+build.1"))
    let prerelease = try #require(ReleaseVersion("v1.10.0-rc.2"))
    let nextPrerelease = try #require(ReleaseVersion("v1.10.0-rc.11"))
    #expect(earlier < prerelease)
    #expect(prerelease < nextPrerelease)
    #expect(nextPrerelease < later)
    #expect(later == ReleaseVersion("v1.10.0"))
    for malformed in ["", "v", "v1.0", "release-1.0.0", "1.0.0-", "1.0.0-rc.01", "1.0.0+", "01.0.0"] {
        #expect(ReleaseVersion(malformed) == nil)
    }
}

@Test func diagnosticsContainOnlyAggregatesEvenWithPopulatedHistory() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let label = "synthetic_private_label"
    let preview = "synthetic_private_preview"
    let name = "synthetic_private_app_name"
    let bundleID = "org.example.synthetic.private.bundle"
    var input = item(preview, kind: .image)
    input.sourceApp = SourceApp(bundleID: bundleID, name: name)
    let added = try await store.add(input, now: date(10))
    _ = try await store.setLabel(added.entry.id, label: label)
    let stats = try await store.storageStats()
    #expect(stats.items == 1)
    #expect(stats.pinned == 1)
    #expect(stats.blobs == 1)
    #expect(stats.bytes > input.representations[0].data.count)
    let preferences = SettingsDiagnostics.Preferences(hideFromCapture: true, recordConcealed: true,
        detectSecretPatterns: true, requireAuthToPasteSecrets: false, checkForUpdates: false, launchAtLogin: false,
        accessibilityGranted: true, shareMode: false, capturePaused: false, alwaysSecretAppCount: 2, secretExpirySeconds: 86_400,
        maxUnpinnedItems: 500, centerPanel: false, shortcuts: [.openPanel: try #require(ShortcutAction.openPanel.defaultBinding)])
    let report = SettingsDiagnostics.build(appVersion: "0.0.1", build: "1",
        macOS: OperatingSystemVersion(majorVersion: 26, minorVersion: 6, patchVersion: 2),
        preferences: preferences, storage: stats, timings: .init(coldLaunchMS: 32.1, panelShownMS: 8.2, panelVisibleMS: .nan),
        state: .ready)
    expectSafe([label, preview, name, bundleID].allSatisfy { !report.contains($0) })
    expectSafe(report.contains("app_version=0.0.1 (1)") && report.contains("shortcut_open=⇧⌘C"))
    expectSafe(report.contains("items=1 pinned=1 secrets=0 blobs=1") && report.contains("history_state=ready"))
    expectSafe(report.contains("panel_visible_ms=unavailable"))
    try await store.close()
}

@Test func loweringItemLimitPrunesImmediatelyAndKeepsPins() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let oldest = try await store.add(item("example oldest", kind: .image), now: date(10)).entry.id
    let pinned = try await store.add(item("example pin"), now: date(20)).entry.id
    _ = try await store.setPinned(pinned, true)
    let newest = try await store.add(item("example newest"), now: date(30)).entry.id
    let removed = try await store.setLimits(.init(maxUnpinnedItems: 1))
    #expect(removed == [oldest])
    let remaining = Set(try await store.loadIndex().entries.map(\.id))
    #expect(remaining == [pinned, newest])
    #expect(try fixture.blobs().isEmpty)
    try await store.close()
}

@Test func changingExpiryUsesTheOriginalSecretClockAndPreservesPins() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let store = try fixture.open()
    let secret = try await store.add(item("example secret"), now: date(10)).entry.id
    let pinned = try await store.add(item("example pin"), now: date(11)).entry.id
    _ = try await store.setSecret(secret, true, now: date(20), secretExpirySeconds: 80)
    _ = try await store.setSecret(pinned, true, now: date(20), secretExpirySeconds: 80)
    _ = try await store.setPinned(pinned, true)
    _ = try await store.markUsed(secret, now: date(30))
    let never = try await store.updateSecretExpiry(previousSeconds: 80, seconds: 0)
    #expect(never.map(\.id) == [secret])
    #expect(never.first?.expiresAt == nil)
    let shorter = try await store.updateSecretExpiry(previousSeconds: 0, seconds: 25)
    #expect(shorter.first?.expiresAt == date(45))
    #expect(try await store.deleteExpired(now: date(46)) == [secret])
    expectSafe(try await store.loadIndex().entries.map(\.id) == [pinned])
    try await store.close()
}
