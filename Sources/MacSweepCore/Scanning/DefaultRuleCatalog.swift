import Foundation

public enum DefaultRuleCatalog {
    public static func cacheRules(home: URL, downloads: URL) -> [CleanupRule] {
        let library = home.appending(path: "Library")
        let day: TimeInterval = 86_400

        return [
            CleanupRule(
                id: "user-caches",
                displayName: "Application caches",
                root: library.appending(path: "Caches"),
                relativePaths: [
                    "com.apple.Safari",
                    "Google",
                    "Microsoft Edge",
                    "org.swift.swiftpm"
                ],
                category: .cachesAndLogs,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Explicit application cache roots"
            ),
            CleanupRule(
                id: "old-logs",
                displayName: "Old application logs",
                root: library.appending(path: "Logs"),
                relativePaths: ["DiagnosticReports"],
                category: .cachesAndLogs,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: 14 * day,
                explanation: "Diagnostic logs older than fourteen days"
            ),
            CleanupRule(
                id: "downloaded-installers",
                displayName: "Old installers",
                root: downloads,
                relativePaths: ["Installers"],
                category: .cachesAndLogs,
                risk: .review,
                action: .moveToTrash,
                minimumAge: 30 * day,
                explanation: "Installers explicitly grouped by MacSweep"
            )
        ]
    }
}
