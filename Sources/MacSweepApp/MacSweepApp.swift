import AppKit
import SwiftUI
import MacSweepCore
import MacSweepUI

@main
struct MacSweepApp: App {
    @StateObject private var store = AppStore(environment: .empty())

    var body: some Scene {
        MenuBarExtra(AppMetadata.name, systemImage: "externaldrive.badge.checkmark") {
            MenuBarSceneContent(store: store)
        }
        .menuBarExtraStyle(.window)

        Window(AppMetadata.name, id: "cleaner") {
            CleanerWindowView(store: store)
        }
        .defaultSize(width: 980, height: 640)
    }
}
