import Testing
@testable import MacSweepUI

@MainActor
@Test func permissionActionUsesFullDiskAccessDestination() {
    let settings = FixtureSystemSettingsGateway()
    let model = SettingsModel(
        systemSettings: settings,
        launchAtLogin: FixtureLaunchAtLoginGateway()
    )

    model.openFullDiskAccess()

    #expect(settings.openedPane == .fullDiskAccess)
}

@MainActor
@Test func launchAtLoginFailureRestoresPreviousValue() async {
    let gateway = FixtureLaunchAtLoginGateway(error: SettingsFixtureError.denied)
    let model = SettingsModel(
        systemSettings: FixtureSystemSettingsGateway(),
        launchAtLogin: gateway
    )

    await model.setLaunchAtLogin(true)

    #expect(model.launchAtLoginEnabled == false)
    #expect(model.errorMessage != nil)
}
