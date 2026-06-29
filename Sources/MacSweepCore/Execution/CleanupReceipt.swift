import Foundation

public struct CleanupReceipt: Codable, Identifiable, Sendable {
    public let id: UUID
    public let appVersion: String
    public let snapshotID: UUID
    public let report: CleanupReport

    public init(
        id: UUID,
        appVersion: String,
        snapshotID: UUID,
        report: CleanupReport
    ) {
        self.id = id
        self.appVersion = appVersion
        self.snapshotID = snapshotID
        self.report = report
    }
}
