import Foundation
import ServiceManagement

@MainActor
enum LoginItem {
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
