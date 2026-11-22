import AppKit
import Testing
@testable import Clipnoir

@Test func firstRunFixturesAcceptAllSevenStatesInBothAppearances() throws {
    #expect(FirstRunFixture.allCases.count == 7)
    for state in FirstRunFixture.allCases {
        for appearance in ["light", "dark"] {
            let options = try #require(PanelDevOptions.parse(
                ["--show-first-run", "--first-run-state", state.rawValue, "--appearance", appearance]))
            #expect(options.showFirstRun)
            #expect(options.firstRunState == state)
            #expect(options.appearance == appearance)
        }
    }
    let live = try #require(PanelDevOptions.parse(["--show-first-run", "--force-untrusted"]))
    #expect(live.firstRunState == nil)
    #expect(live.forceUntrusted)
    for flags in [["--first-run-state", "step1"], ["--show-first-run", "--first-run-state", "other"],
                  ["--show-first-run", "--show-settings"], ["--show-first-run", "--show-panel"]] {
        #expect(PanelDevOptions.parse(flags) == nil)
    }
}

@Test func screenshotFixtureAcceptsCaptureAppearanceAndReleaseOverridesTogether() throws {
    let options = try #require(PanelDevOptions.parse(["--show-first-run", "--first-run-state", "step3",
        "--capture-visible", "--simulate-reduce-transparency", "--simulate-increase-contrast",
        "--simulate-reduce-motion", "--fake-update", "9.9.9"]))
    #expect(options.captureVisible)
    #expect(options.simulateReduceTransparency)
    #expect(options.simulateIncreaseContrast)
    #expect(options.simulateReduceMotion)
    #expect(options.fakeUpdate == "9.9.9")
    #expect(PanelDevOptions.parse(["--fake-update", "invalid"]) == nil)
}

@Test @MainActor func screenshotFixtureEnablesAllThreeDisplayTreatments() throws {
    let accessibility = DisplayAccessibility.shared
    let options = try #require(PanelDevOptions.parse(["--simulate-reduce-transparency",
        "--simulate-increase-contrast", "--simulate-reduce-motion"]))
    accessibility.simulate(options)
    defer { accessibility.simulate(PanelDevOptions()) }
    #expect(accessibility.reduceTransparency)
    #expect(accessibility.increaseContrast)
    #expect(accessibility.reduceMotion)
}

@Test @MainActor func screenshotPanelKeepsAClippedSurfaceAndNativeShadow() throws {
    _ = NSApplication.shared
    let panel = ClipboardPanel(model: HistoryModel(), forceUntrusted: true, shareMode: true,
                               captureVisible: true, checkNow: {})
    let surface = try #require(panel.contentView)
    #expect(surface.clipsToBounds)
    #expect(surface.layer?.masksToBounds == true)
    #expect(surface.layer?.cornerRadius == 16)
    #expect(panel.hasShadow)
    #expect(!panel.isOpaque)
    #expect(panel.sharingType == .readOnly)
}
