@testable import MacSweepPlatform

enum SettingsFixtureError: Error {
    case denied
}

final class FixtureSystemSettingsGateway: SystemSettingsGateway {
    private(set) var openedPane: SettingsPane?

    func open(_ pane: SettingsPane) {
        openedPane = pane
    }
}

actor FixtureLaunchAtLoginGateway: LaunchAtLoginGateway {
    let error: Error?
    private var enabled = false

    init(error: Error? = nil) {
        self.error = error
    }

    func status() async -> Bool {
        enabled
    }

    func setEnabled(_ enabled: Bool) async throws {
        if let error {
            throw error
        }
        self.enabled = enabled
    }
}
