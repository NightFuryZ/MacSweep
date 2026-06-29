import Foundation
import MacSweepCore

public protocol WorkspaceGateway: Sendable {
    func installedApplications(in roots: [URL]) async -> [InstalledApplication]
    func isApplicationRunning(bundleIdentifier: String) async -> Bool
}
