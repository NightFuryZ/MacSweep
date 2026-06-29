import Foundation
import MacSweepCore

public protocol WorkspaceGateway: ExecutionRuntime, Sendable {
    func installedApplications(in roots: [URL]) async -> [InstalledApplication]
    func isApplicationRunning(bundleIdentifier: String) async -> Bool
}
