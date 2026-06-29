import AppKit
import SwiftUI
import MacSweepCore

@main
struct MacSweepApp: App {
    var body: some Scene {
        MenuBarExtra(AppMetadata.name, systemImage: "externaldrive.badge.checkmark") {
            Text(AppMetadata.name)
            Divider()
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .menuBarExtraStyle(.window)
    }
}
