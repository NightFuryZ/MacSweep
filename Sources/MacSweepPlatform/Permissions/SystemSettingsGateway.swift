import AppKit
import Foundation

public enum SettingsPane: Equatable {
    case fullDiskAccess
}

public protocol SystemSettingsGateway: AnyObject {
    func open(_ pane: SettingsPane)
}

public final class LocalSystemSettings: SystemSettingsGateway {
    public init() {}

    public func open(_ pane: SettingsPane) {
        let url = URL(
            string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
        )!
        NSWorkspace.shared.open(url)
    }
}
