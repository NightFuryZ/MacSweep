import AppKit
import Foundation
import SwiftUI
import MacSweepCore
import MacSweepUI
import MacSweepPlatform

@main
struct MacSweepApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var store = AppStore(environment: .empty())
    @StateObject private var settingsModel = SettingsModel(
        systemSettings: LocalSystemSettings(),
        launchAtLogin: LocalLaunchAtLogin()
    )
    private let receiptsURL = FileManager.default
        .homeDirectoryForCurrentUser
        .appending(path: "Library/Application Support/MacSweep/Receipts")

    var body: some Scene {
        MenuBarExtra(AppMetadata.name, systemImage: "externaldrive.badge.checkmark") {
            MenuBarSceneContent(store: store)
        }
        .menuBarExtraStyle(.window)

        Window(AppMetadata.name, id: "cleaner") {
            CleanerWindowView(store: store)
        }
        .defaultSize(width: 980, height: 640)

        Settings {
            SettingsView(
                model: settingsModel,
                receiptsURL: receiptsURL
            )
        }
    }
}
