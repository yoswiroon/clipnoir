import Testing
@testable import ClipnoirCore

@Test func firstRunShowsOnlyWhenThisLaunchCreatesAnEmptyStore() {
    #expect(FirstRunDecision.decide(hasCompletionKey: false, storeExisted: false, createdEmptyStore: true) == .show)
    #expect(FirstRunDecision.decide(hasCompletionKey: false, storeExisted: true, createdEmptyStore: false) == .markCompleted)
    #expect(FirstRunDecision.decide(hasCompletionKey: false, storeExisted: false, createdEmptyStore: false) == .none)
    #expect(FirstRunDecision.decide(hasCompletionKey: true, storeExisted: false, createdEmptyStore: true) == .none)
    #expect(FirstRunDecision.decide(hasCompletionKey: true, storeExisted: true, createdEmptyStore: false) == .none)
}

@Test func firstRunMovesBackwardAndContinuesWithAlreadyGrantedPermission() {
    var flow = FirstRunFlow()
    flow.continueForward(trusted: true)
    #expect(flow.step == .accessibility(.granted))
    flow.back(trusted: true)
    #expect(flow.step == .welcome)
    flow.continueForward(trusted: true)
    flow.continueForward(trusted: true)
    #expect(flow.step == .ready(copyOnly: false, noticed: false))
    flow.back(trusted: false)
    #expect(flow.step == .accessibility(.waiting))
}

@Test func firstRunCanSkipAndNoticeThePanelInCopyOnlyMode() {
    var flow = FirstRunFlow()
    flow.panelOpened()
    #expect(flow.step == .welcome)
    flow.continueForward(trusted: false)
    flow.continueForward(trusted: false)
    flow.panelOpened()
    #expect(flow.step == .accessibility(.waiting))
    flow.skipPermission()
    #expect(flow.step == .ready(copyOnly: true, noticed: false))
    flow.panelOpened()
    #expect(flow.step == .ready(copyOnly: true, noticed: true))
    flow.back(trusted: true)
    flow.continueForward(trusted: true)
    #expect(flow.step == .ready(copyOnly: false, noticed: false))
}

@Test func firstRunWaitsForASettingsVisitAndThreeSecondsBackInTheWindow() {
    let start = ContinuousClock.now
    var flow = FirstRunFlow(step: .accessibility(.waiting))
    flow.visitedSystemSettings()
    flow.returnedToWindow(at: start)
    flow.checkPermission(trusted: false, now: start + .seconds(5))
    #expect(flow.step == .accessibility(.waiting))
    flow.openedSystemSettings()
    flow.returnedToWindow(at: start + .seconds(6))
    flow.checkPermission(trusted: false, now: start + .seconds(10))
    #expect(flow.step == .accessibility(.waiting))
    flow.visitedSystemSettings()
    flow.checkPermission(trusted: false, now: start + .seconds(30))
    #expect(flow.step == .accessibility(.waiting))
    flow.returnedToWindow(at: start + .seconds(60))
    flow.checkPermission(trusted: false, now: start + .seconds(62))
    #expect(flow.step == .accessibility(.waiting))
    flow.leftWindow()
    flow.checkPermission(trusted: false, now: start + .seconds(65))
    #expect(flow.step == .accessibility(.waiting))
    flow.returnedToWindow(at: start + .seconds(70))
    flow.checkPermission(trusted: false, now: start + .seconds(73))
    #expect(flow.step == .accessibility(.troubleshooting))
    flow.checkPermission(trusted: true, now: start + .seconds(74))
    #expect(flow.step == .accessibility(.granted))
}

@Test func firstRunGrantWinsBeforeShowingTroubleshooting() {
    let start = ContinuousClock.now
    var flow = FirstRunFlow(step: .accessibility(.waiting))
    flow.openedSystemSettings()
    flow.visitedSystemSettings()
    flow.returnedToWindow(at: start)
    flow.checkPermission(trusted: true, now: start + .seconds(3))
    #expect(flow.step == .accessibility(.granted))
    flow.checkPermission(trusted: false, now: start + .seconds(4))
    #expect(flow.step == .accessibility(.waiting))
}

@Test func firstRunLoginChoiceDefaultsOnAndProducesAnIntentOnlyAtFinish() {
    var flow = FirstRunFlow()
    #expect(flow.openAtLogin)
    #expect(flow.finish() == nil)
    flow.continueForward(trusted: false)
    #expect(flow.finish() == nil)
    flow.skipPermission()
    var optedOut = flow
    optedOut.openAtLogin = false
    optedOut.back(trusted: false)
    optedOut.skipPermission()
    #expect(optedOut.finish()?.openAtLogin == false)
    #expect(optedOut.finish() == nil)
    #expect(flow.finish()?.openAtLogin == true)
    #expect(flow.finish() == nil)
}

@Test func firstRunUpdateChoiceDefaultsOnAndSurvivesGoingBack() {
    var flow = FirstRunFlow()
    #expect(flow.checkForUpdates)
    #expect(flow.finish() == nil)
    flow.continueForward(trusted: false)
    #expect(flow.finish() == nil)
    flow.skipPermission()
    var optedOut = flow
    optedOut.checkForUpdates = false
    optedOut.back(trusted: false)
    optedOut.skipPermission()
    let choices = optedOut.finish()
    #expect(choices?.checkForUpdates == false)
    #expect(choices?.openAtLogin == true)
    #expect(optedOut.finish() == nil)
    #expect(flow.finish()?.checkForUpdates == true)
}

@Test func storeReportsCreationOnlyWhenThisOpenInitializesTheEmptyDatabase() async throws {
    let fixture = try StoreFixture()
    defer { fixture.clean() }
    let fresh = try fixture.open()
    #expect(fresh.createdEmptyStore)
    try await fresh.close()
    let previous = try fixture.open()
    #expect(!previous.createdEmptyStore)
    try await previous.close()
}
