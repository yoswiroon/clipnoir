import Testing
import Security
@testable import ClipnoirCore

@Test func menuBarResolvesShareModeAndPauseIndependently() {
    #expect(MenuBarState.resolve(shareMode: false, paused: false) == .normal)
    #expect(MenuBarState.resolve(shareMode: false, paused: true) == .paused)
    #expect(MenuBarState.resolve(shareMode: true, paused: false) == .share)
    #expect(MenuBarState.resolve(shareMode: true, paused: true) == .sharePaused)
}

@Test func historyFailureMapping() {
    let cases: [(HistoryStoreError, HistoryFailure, Bool)] = [
        (.keyMissing, .keyLost, true), (.keyUnusable, .keyWrong, true),
        (.keyUnavailable, .keyUnavailable, false),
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

@Test func keychainStatusMapping() {
    #expect(HistoryStoreError.keychainFailure(for: errSecSuccess) == nil)
    #expect(HistoryStoreError.keychainFailure(for: errSecItemNotFound) == .keyMissing)
    let unavailable: [OSStatus] = [
        errSecInteractionNotAllowed, errSecInteractionRequired, errSecInDarkWake,
        errSecAuthFailed, errSecUserCanceled, errSecNotAvailable, errSecServiceNotAvailable,
        errAuthorizationDenied, errAuthorizationCanceled, errAuthorizationInteractionNotAllowed, errAuthorizationInternal,
        -2147416032, -2147416031, -2147416030, -2147413984, -2147413983, -2147413982,
        -2147415840, -2147415839, -2147413792, -2147413791, 100060
    ]
    for status in unavailable { #expect(HistoryStoreError.keychainFailure(for: status) == .keyUnavailable) }
    for status in [errSecDecode, errSecDuplicateItem, errSecInvalidKeychain] {
        #expect(HistoryStoreError.keychainFailure(for: status) == .keyUnusable)
    }
}
