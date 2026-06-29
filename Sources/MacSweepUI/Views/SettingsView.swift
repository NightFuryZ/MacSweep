import AppKit
import SwiftUI
import MacSweepCore

public struct SettingsView: View {
    @StateObject private var model: SettingsModel
    private let receiptsURL: URL

    public init(model: SettingsModel, receiptsURL: URL) {
        _model = StateObject(wrappedValue: model)
        self.receiptsURL = receiptsURL
    }

    public var body: some View {
        Form {
            Toggle(
                "Launch MacSweep at login",
                isOn: Binding(
                    get: { model.launchAtLoginEnabled },
                    set: { value in
                        Task {
                            await model.setLaunchAtLogin(value)
                        }
                    }
                )
            )

            LabeledContent("Full Disk Access") {
                Button("Open Settings") {
                    model.openFullDiskAccess()
                }
            }

            LabeledContent("Cleanup receipts") {
                Button("Open Folder") {
                    NSWorkspace.shared.open(receiptsURL)
                }
            }

            LabeledContent("Version", value: "0.1.0")

            if let message = model.errorMessage {
                Text(message)
                    .foregroundStyle(.red)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .task {
            await model.load()
        }
    }
}
