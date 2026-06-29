import Foundation

public struct StaleResourceError: LocalizedError, Equatable, Sendable {
    public let path: String

    public var errorDescription: String? {
        "Resource changed after scanning: \(path)"
    }

    public init(path: String) {
        self.path = path
    }
}

public struct RuntimeResourceError: LocalizedError, Equatable, Sendable {
    public let path: String
    public let bundleIdentifier: String

    public var errorDescription: String? {
        "Resource is still in use by \(bundleIdentifier): \(path)"
    }

    public init(path: String, bundleIdentifier: String) {
        self.path = path
        self.bundleIdentifier = bundleIdentifier
    }
}

public protocol ExecutionRuntime: Sendable {
    func isApplicationRunning(bundleIdentifier: String) async -> Bool
}

public protocol ExecutionFileSystem: Sendable {
    func validateCurrentFingerprint(
        _ fingerprint: FileFingerprint,
        at url: URL,
        allowedRoot: URL
    ) async throws -> Int64

    func removeItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws

    func trashItem(
        at url: URL,
        expectedFingerprint: FileFingerprint,
        allowedRoot: URL
    ) async throws -> URL?
}

public enum CleanupOutcomeStatus: String, Codable, Sendable {
    case succeeded, skipped, failed
}

public struct CleanupErrorInfo: Codable, Hashable, Sendable {
    public let domain: String
    public let code: Int
    public let message: String

    public init(_ error: Error) {
        let value = error as NSError
        domain = value.domain
        code = value.code
        message = value.localizedDescription
    }

    public init(domain: String, code: Int, message: String) {
        self.domain = domain
        self.code = code
        self.message = message
    }
}

public struct CleanupOutcome: Codable, Hashable, Sendable {
    public let operationID: UUID
    public let originalURL: URL
    public let resultingTrashURL: URL?
    public let action: CleanupAction
    public let estimatedBytes: Int64
    public let actualReclaimedBytes: Int64
    public let status: CleanupOutcomeStatus
    public let error: CleanupErrorInfo?

    public init(
        operationID: UUID,
        originalURL: URL,
        resultingTrashURL: URL?,
        action: CleanupAction,
        estimatedBytes: Int64,
        actualReclaimedBytes: Int64,
        status: CleanupOutcomeStatus,
        error: CleanupErrorInfo?
    ) {
        self.operationID = operationID
        self.originalURL = originalURL
        self.resultingTrashURL = resultingTrashURL
        self.action = action
        self.estimatedBytes = estimatedBytes
        self.actualReclaimedBytes = actualReclaimedBytes
        self.status = status
        self.error = error
    }
}

public struct CleanupReport: Identifiable, Codable, Hashable, Sendable {
    public let id: UUID
    public let planID: UUID
    public let startedAt: Date
    public let completedAt: Date
    public let outcomes: [CleanupOutcome]

    public init(
        id: UUID,
        planID: UUID,
        startedAt: Date,
        completedAt: Date,
        outcomes: [CleanupOutcome]
    ) {
        self.id = id
        self.planID = planID
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.outcomes = outcomes
    }
}

public actor CleanupExecutor {
    private let fileSystem: any ExecutionFileSystem
    private let runtime: (any ExecutionRuntime)?

    public init(fileSystem: any ExecutionFileSystem, runtime: (any ExecutionRuntime)? = nil) {
        self.fileSystem = fileSystem
        self.runtime = runtime
    }

    public func execute(_ plan: CleanupPlan) async -> CleanupReport {
        let startedAt = Date()
        var outcomes: [CleanupOutcome] = []

        for operation in plan.operations {
            guard Task.isCancelled == false else {
                break
            }

            do {
                if let runtimeBundleIdentifier = operation.runtimeBundleIdentifier,
                   let runtime,
                   await runtime.isApplicationRunning(bundleIdentifier: runtimeBundleIdentifier) {
                    throw RuntimeResourceError(
                        path: operation.url.path,
                        bundleIdentifier: runtimeBundleIdentifier
                    )
                }

                let currentBytes = try await fileSystem.validateCurrentFingerprint(
                    operation.fingerprint,
                    at: operation.url,
                    allowedRoot: operation.allowedRoot
                )

                var trashURL: URL?
                switch operation.action {
                case .permanentDelete:
                    try await fileSystem.removeItem(
                        at: operation.url,
                        expectedFingerprint: operation.fingerprint,
                        allowedRoot: operation.allowedRoot
                    )
                case .moveToTrash:
                    trashURL = try await fileSystem.trashItem(
                        at: operation.url,
                        expectedFingerprint: operation.fingerprint,
                        allowedRoot: operation.allowedRoot
                    )
                case .reportOnly:
                    break
                }

                outcomes.append(
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: trashURL,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: operation.action == .permanentDelete ? currentBytes : 0,
                        status: .succeeded,
                        error: nil
                    )
                )
            } catch let error as StaleResourceError {
                outcomes.append(
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: nil,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: 0,
                        status: .skipped,
                        error: CleanupErrorInfo(error)
                    )
                )
            } catch let error as RuntimeResourceError {
                outcomes.append(
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: nil,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: 0,
                        status: .skipped,
                        error: CleanupErrorInfo(error)
                    )
                )
            } catch {
                outcomes.append(
                    CleanupOutcome(
                        operationID: operation.id,
                        originalURL: operation.url,
                        resultingTrashURL: nil,
                        action: operation.action,
                        estimatedBytes: operation.estimatedBytes,
                        actualReclaimedBytes: 0,
                        status: .failed,
                        error: CleanupErrorInfo(error)
                    )
                )
            }
        }

        return CleanupReport(
            id: UUID(),
            planID: plan.id,
            startedAt: startedAt,
            completedAt: Date(),
            outcomes: outcomes
        )
    }
}
