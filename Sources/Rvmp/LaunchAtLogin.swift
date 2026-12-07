import Foundation
import ServiceManagement

@MainActor
struct LaunchAtLogin {
    var isEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    var statusNote: String? {
        switch SMAppService.mainApp.status {
        case .requiresApproval:
            return "Approve Rvmp in System Settings > General > Login Items."
        case .notRegistered, .enabled, .notFound:
            return nil
        @unknown default:
            return nil
        }
    }

    func set(_ enabled: Bool) throws {
        let status = SMAppService.mainApp.status
        if enabled {
            guard status != .enabled else { return }
            try SMAppService.mainApp.register()
        } else {
            guard status == .enabled || status == .requiresApproval else { return }
            try SMAppService.mainApp.unregister()
        }
    }
}
