import Foundation
import ServiceManagement

public protocol LaunchAtLoginGateway: Sendable {
    func status() async -> Bool
    func setEnabled(_ enabled: Bool) async throws
}

public actor LocalLaunchAtLogin: LaunchAtLoginGateway {
    public init() {}

    public func status() async -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    public func setEnabled(_ enabled: Bool) async throws {
        if enabled {
            try SMAppService.mainApp.register()
        } else {
            try await SMAppService.mainApp.unregister()
        }
    }
}
