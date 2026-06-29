import Foundation
import MacSweepPlatform

@MainActor
public final class SettingsModel: ObservableObject {
    @Published public private(set) var launchAtLoginEnabled = false
    @Published public private(set) var errorMessage: String?

    private let systemSettings: any SystemSettingsGateway
    private let launchAtLogin: any LaunchAtLoginGateway

    public init(
        systemSettings: any SystemSettingsGateway,
        launchAtLogin: any LaunchAtLoginGateway
    ) {
        self.systemSettings = systemSettings
        self.launchAtLogin = launchAtLogin
    }

    public func load() async {
        launchAtLoginEnabled = await launchAtLogin.status()
    }

    public func openFullDiskAccess() {
        systemSettings.open(.fullDiskAccess)
    }

    public func setLaunchAtLogin(_ enabled: Bool) async {
        let previous = launchAtLoginEnabled
        launchAtLoginEnabled = enabled
        do {
            try await launchAtLogin.setEnabled(enabled)
            errorMessage = nil
        } catch {
            launchAtLoginEnabled = previous
            errorMessage = String(describing: error)
        }
    }
}
