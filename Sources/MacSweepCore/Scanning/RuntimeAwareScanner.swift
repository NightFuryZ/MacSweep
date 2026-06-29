import Foundation

public struct RuntimeAwareScanner: ResourceScanner {
    public let id: String
    private let base: any ResourceScanner
    private let blockers: [String: String]
    private let isRunning: @Sendable (String) async -> Bool

    public init(
        id: String,
        base: any ResourceScanner,
        blockers: [String: String],
        isRunning: @escaping @Sendable (String) async -> Bool
    ) {
        self.id = id
        self.base = base
        self.blockers = blockers
        self.isRunning = isRunning
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        let result = await base.scan(context: context)
        let candidates = await result.candidates.asyncMap { candidate in
            guard let bundleID = blockers[candidate.resourceKind] else {
                return candidate
            }

            let protectedCandidate = candidate.withRuntimeBundleIdentifier(bundleID)
            guard await isRunning(bundleID) else {
                return protectedCandidate
            }

            return protectedCandidate.withPermissionStatus(.blocked)
        }

        return ScannerResult(
            scannerID: id,
            candidates: candidates,
            failure: result.failure
        )
    }
}

private extension Array {
    func asyncMap<T: Sendable>(
        _ transform: @Sendable (Element) async -> T
    ) async -> [T] {
        var values: [T] = []
        values.reserveCapacity(count)
        for element in self {
            values.append(await transform(element))
        }
        return values
    }
}
