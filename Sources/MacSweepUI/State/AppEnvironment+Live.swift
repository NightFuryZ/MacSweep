import Foundation
import MacSweepCore
import MacSweepPlatform

extension AppEnvironment {
    public static func live() -> AppEnvironment {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let library = home.appending(path: "Library")
        let downloads = home.appending(path: "Downloads")
        let fileSystem = LocalFileSystem(homeDirectory: home)
        let workspace = LocalWorkspace()
        let receipts = ReceiptStore(
            directory: library.appending(path: "Application Support/MacSweep/Receipts")
        )
        let cachesScanner = RuleScanner(
            id: "caches",
            rules: DefaultRuleCatalog.cacheRules(home: home, downloads: downloads)
        )
        let developerScanner = RuntimeAwareScanner(
            id: "developer",
            base: RuleScanner(
                id: "developer-rules",
                rules: DeveloperRuleCatalog.rules(home: home)
            ),
            blockers: [
                "orbstack-data": "dev.orbstack",
                "docker-data": "com.docker.docker"
            ],
            isRunning: { bundleIdentifier in
                await workspace.isApplicationRunning(bundleIdentifier: bundleIdentifier)
            }
        )
        let applicationRoots = [
            URL(fileURLWithPath: "/Applications"),
            home.appending(path: "Applications"),
            URL(fileURLWithPath: "/System/Applications"),
            URL(fileURLWithPath: "/System/Applications/Utilities"),
            URL(fileURLWithPath: "/System/Library/CoreServices")
        ]
        let supportRoots = [
            "Application Support",
            "Caches",
            "Logs",
            "Preferences",
            "Saved Application State",
            "HTTPStorages",
            "WebKit",
            "Containers",
            "Group Containers"
        ].map { library.appending(path: $0) }
        let scanners: [any ResourceScanner] = [
            cachesScanner,
            developerScanner,
            LiveApplicationResourceScanner(
                workspace: workspace,
                fileSystem: fileSystem,
                applicationRoots: applicationRoots,
                supportRoots: supportRoots
            ),
            TrashScanner(trashURL: home.appending(path: ".Trash"))
        ]
        let coordinator = ScanCoordinator(scanners: scanners, maxConcurrent: 3)
        let executor = CleanupExecutor(fileSystem: fileSystem, runtime: workspace)
        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            ?? "0.1.0"

        return AppEnvironment(
            scanEvents: {
                coordinator.events(
                    context: ScanContext(fileSystem: fileSystem, now: Date())
                )
            },
            makePlan: { snapshot, ids, acknowledged in
                try CleanupPlanner().makePlan(
                    snapshot: snapshot,
                    selectedIDs: ids,
                    riskAcknowledged: acknowledged
                )
            },
            execute: { plan in
                await executor.execute(plan)
            },
            writeReceipt: { snapshot, report in
                let receipt = CleanupReceipt(
                    id: UUID(),
                    appVersion: appVersion,
                    snapshotID: snapshot.id,
                    report: report
                )
                _ = try await receipts.write(receipt)
            },
            freeDiskBytes: {
                let values = try? home.resourceValues(
                    forKeys: [.volumeAvailableCapacityForImportantUsageKey]
                )
                return Int64(values?.volumeAvailableCapacityForImportantUsage ?? 0)
            },
            loadReceipts: {
                await receipts.readAll()
            }
        )
    }
}
