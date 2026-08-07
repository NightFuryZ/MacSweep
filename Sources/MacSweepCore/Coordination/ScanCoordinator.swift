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

                var indexedResults = [ScannerResult?](repeating: nil, count: scanners.count)
                var completed = 0
                let concurrency = max(maxConcurrent, 1)

                await withTaskGroup(of: (Int, ScannerResult).self) { group in
                    let initialCount = min(concurrency, scanners.count)
                    for index in 0..<initialCount {
                        let scanner = scanners[index]
                        group.addTask {
                            (index, await scanner.scan(context: context))
                        }
                    }

                    var nextIndex = initialCount
                    while let (index, result) = await group.next() {
                        guard Task.isCancelled == false else {
                            group.cancelAll()
                            break
                        }

                        indexedResults[index] = result
                        completed += 1
                        continuation.yield(
                            .scannerCompleted(
                                id: result.scannerID,
                                completed: completed,
                                total: scanners.count
                            )
                        )

                        if nextIndex < scanners.count {
                            let index = nextIndex
                            let scanner = scanners[index]
                            nextIndex += 1
                            group.addTask {
                                (index, await scanner.scan(context: context))
                            }
                        }
                    }
                }

                if Task.isCancelled {
                    continuation.finish()
                    return
                }

                let results = indexedResults.compactMap { $0 }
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
