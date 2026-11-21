import Foundation
import ServiceManagement

@MainActor
enum LoginItem {
    static var approvalNote: String {
        String(localized: "Allow Clipnoir in Login Items to finish enabling launch at login.", comment: "Login item approval instructions")
    }

    static var failureNote: String {
        String(localized: "Couldn’t change launch at login.", comment: "Login item change failed")
    }

    static func setEnabled(_ enabled: Bool) throws -> SMAppService.Status {
        let service = SMAppService.mainApp
        let status = service.status
        do {
            if enabled, status != .enabled, status != .requiresApproval {
                try service.register()
            } else if !enabled, status == .enabled || status == .requiresApproval {
                try service.unregister()
            }
        } catch {
            if enabled, service.status == .requiresApproval { return .requiresApproval }
            throw error
        }
        return service.status
    }

    static func run(_ action: String) -> Int32 {
        var code = "none"
        do {
            switch action {
            case "register": try SMAppService.mainApp.register()
            case "unregister": try SMAppService.mainApp.unregister()
            default: break
            }
        } catch { code = String((error as NSError).code) }
        let status: String
        switch SMAppService.mainApp.status {
        case .notRegistered: status = "notRegistered"
        case .enabled: status = "enabled"
        case .requiresApproval: status = "requiresApproval"
        case .notFound: status = "notFound"
        @unknown default: status = "unknown"
        }
        print("login_item=\(status) error=\(code) bundle_path=\(Bundle.main.bundlePath)")
        return code == "none" ? 0 : 1
    }
}
