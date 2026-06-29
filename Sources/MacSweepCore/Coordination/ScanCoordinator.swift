import Foundation

public enum ScanEvent: Sendable {
    case started(totalScanners: Int)
    case scannerCompleted(id: String, completed: Int, total: Int)
    case finished(ScanSnapshot)

    public var snapshot: ScanSnapshot? {
        if case .finished(let value) = self {
            return value
        }
        return nil
    }
}

public struct ScanCoordinator: Sendable {
    public let scanners: [any ResourceScanner]
    public let maxConcurrent: Int

    public init(scanners: [any ResourceScanner], maxConcurrent: Int) {
        self.scanners = scanners
        self.maxConcurrent = maxConcurrent
    }

    public func events(context: ScanContext) -> AsyncStream<ScanEvent> {
        AsyncStream { continuation in
            let task = Task(priority: .utility) {
                let startedAt = Date()
                continuation.yield(.started(totalScanners: scanners.count))

                var results: [ScannerResult] = []
                var completed = 0
                let concurrency = max(maxConcurrent, 1)

                for batchStart in stride(from: 0, to: scanners.count, by: concurrency) {
                    if Task.isCancelled {
                        break
                    }

                    let batchEnd = min(batchStart + concurrency, scanners.count)
                    let batch = Array(scanners[batchStart..<batchEnd])

                    let batchResults = await withTaskGroup(
                        of: ScannerResult.self,
                        returning: [ScannerResult].self
                    ) { group in
                        for scanner in batch {
                            group.addTask {
                                await scanner.scan(context: context)
                            }
                        }

                        var values: [ScannerResult] = []
                        for await value in group {
                            values.append(value)
                        }
                        return values
                    }

                    results.append(contentsOf: batchResults)
                    for result in batchResults {
                        if Task.isCancelled {
                            break
                        }

                        completed += 1
                        continuation.yield(
                            .scannerCompleted(
                                id: result.scannerID,
                                completed: completed,
                                total: scanners.count
                            )
                        )
                    }
                }

                if Task.isCancelled {
                    continuation.finish()
                    return
                }

                let snapshot = ScanSnapshot(
                    id: UUID(),
                    startedAt: startedAt,
                    completedAt: Date(),
                    candidates: results.flatMap(\.candidates),
                    completedScannerIDs: Set(results.filter { $0.failure == nil }.map(\.scannerID)),
                    failures: results.compactMap(\.failure)
                )
                continuation.yield(.finished(snapshot))
                continuation.finish()
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }
}
