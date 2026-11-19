import Security

extension HistoryStoreError {
    public static func keychainFailure(for status: OSStatus) -> Self? {
        switch status {
        case errSecSuccess: nil
        case errSecItemNotFound: .keyMissing
        case errSecInteractionNotAllowed, errSecInteractionRequired, errSecInDarkWake,
             errSecAuthFailed, errSecUserCanceled, errSecNotAvailable, errSecServiceNotAvailable,
             errAuthorizationDenied, errAuthorizationCanceled, errAuthorizationInteractionNotAllowed,
             // The legacy authorization agent can be interrupted while a prompt is open.
             errAuthorizationInternal,
             // Legacy CSSM CSP and DL operation/object authorization failures.
             -2147416032, -2147416031, -2147416030, -2147413984, -2147413983, -2147413982,
             // Legacy CSSM CSP and DL no-interaction and user-canceled statuses.
             -2147415840, -2147415839, -2147413792, -2147413791,
             // OSStatus encoding of Darwin ETIMEDOUT (kPOSIXErrorBase + ETIMEDOUT).
             100060:
            .keyUnavailable
        default: .keyUnusable
        }
    }
}
