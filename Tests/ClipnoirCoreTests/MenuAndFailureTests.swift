import Testing
@testable import ClipnoirCore

@Test func menuBarPrecedence() {
    #expect(MenuBarState.resolve(shareMode: false, paused: false) == .normal)
    #expect(MenuBarState.resolve(shareMode: false, paused: true) == .paused)
    #expect(MenuBarState.resolve(shareMode: true, paused: false) == .share)
    #expect(MenuBarState.resolve(shareMode: true, paused: true) == .share)
}

@Test func historyFailureMapping() {
    let cases: [(HistoryStoreError, HistoryFailure, Bool)] = [
        (.keyMissing, .keyLost, true), (.keyUnusable, .keyWrong, true),
        (.keyMismatch, .keyWrong, true), (.unsupportedSchema, .newerVersion, true),
        (.sqlite(operation: "test", code: 1), .unreadable, false),
        (.io(operation: "test", code: 1), .unreadable, false),
        (.corruptRow, .unreadable, false), (.closed, .unreadable, false),
        (.invalidItem, .unreadable, false), (.itemTooLarge, .unreadable, false),
        (.itemNotFound, .unreadable, false)
    ]
    for (error, expected, reset) in cases {
        let failure = HistoryFailure(error)
        #expect(failure == expected)
        #expect(failure.offersReset == reset)
    }
    struct Other: Error {}
    #expect(HistoryFailure(Other()) == .unreadable)
    #expect(!HistoryFailure(Other()).offersReset)
}
