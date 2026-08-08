import AppKit
import SwiftUI

public struct MenuBarPopoverView: View {
    @ObservedObject var store: AppStore
    let openWindow: () -> Void

    public init(store: AppStore, openWindow: @escaping () -> Void) {
        self.store = store
        self.openWindow = openWindow
    }

    public var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("MacSweep")
                    .font(.headline)
                Spacer()
                Text(store.freeSpaceText)
                    .foregroundStyle(.secondary)
            }
            .padding(14)

            Divider()

            VStack(spacing: 8) {
                Text(store.reclaimableText)
                    .font(.system(size: 30, weight: .semibold))
                Text("available to clean")
                    .foregroundStyle(.secondary)

                HStack {
                    LabeledContent("Safe", value: store.safeTotalText)
                    LabeledContent("Review", value: store.reviewTotalText)
                }
                .font(.subheadline)

                Button {
                    if store.phase == .scanning {
                        store.cancelCurrentOperation()
                    } else {
                        store.startScan()
                    }
                } label: {
                    Label(
                        store.phase == .scanning ? "Cancel Scan" : "Scan Again",
                        systemImage: "arrow.clockwise"
                    )
                }
                .buttonStyle(.borderedProminent)
                .disabled(store.phase == .cleaning)
            }
            .padding(18)

            Divider()

            Button(action: openWindow) {
                popoverActionLabel("Open Details", systemImage: "sidebar.left")
            }
            .buttonStyle(.plain)
            .padding(.vertical, LayoutMetrics.popoverActionVerticalPadding)

            Divider()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                popoverActionLabel("Quit MacSweep", systemImage: "xmark")
            }
            .buttonStyle(.plain)
            .padding(.vertical, LayoutMetrics.popoverActionVerticalPadding)
        }
        .frame(width: 320)
        .task {
            if store.phase == .idle {
                store.startScan()
            }
        }
    }

    private func popoverActionLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.body)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
    }
}

public struct MenuBarSceneContent: View {
    @Environment(\.openWindow) private var openWindow
    @ObservedObject var store: AppStore

    public init(store: AppStore) {
        self.store = store
    }

    public var body: some View {
        MenuBarPopoverView(store: store) {
            openWindow(id: "cleaner")
        }
    }
}
