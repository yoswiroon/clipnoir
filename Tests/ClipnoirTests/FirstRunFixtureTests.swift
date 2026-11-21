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
