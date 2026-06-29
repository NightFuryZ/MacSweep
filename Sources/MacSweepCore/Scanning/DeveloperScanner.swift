import Foundation

public enum DeveloperRuleCatalog {
    public static func rules(home: URL) -> [CleanupRule] {
        let library = home.appending(path: "Library")
        return [
            CleanupRule(
                id: "xcode-derived-data",
                displayName: "Xcode DerivedData",
                root: library.appending(path: "Developer/Xcode"),
                relativePaths: ["DerivedData"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Reproducible Xcode build output"
            ),
            CleanupRule(
                id: "xcode-archives",
                displayName: "Xcode Archives",
                root: library.appending(path: "Developer/Xcode"),
                relativePaths: ["Archives"],
                category: .developerResources,
                risk: .review,
                action: .moveToTrash,
                minimumAge: nil,
                explanation: "Archives may be needed for symbolication"
            ),
            CleanupRule(
                id: "npm-cache",
                displayName: "npm cache",
                root: home.appending(path: ".npm"),
                relativePaths: ["_cacache"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Package downloads can be fetched again"
            ),
            CleanupRule(
                id: "orbstack-data",
                displayName: "OrbStack data",
                root: library.appending(path: "Group Containers"),
                relativePaths: ["HUAQ24HBR6.dev.orbstack"],
                category: .developerResources,
                risk: .risky,
                action: .moveToTrash,
                minimumAge: nil,
                explanation: "Contains virtual machines, images, containers, and volumes"
            ),
            CleanupRule(
                id: "docker-data",
                displayName: "Docker Desktop data",
                root: library.appending(path: "Containers"),
                relativePaths: ["com.docker.docker"],
                category: .developerResources,
                risk: .risky,
                action: .moveToTrash,
                minimumAge: nil,
                explanation: "Contains images, containers, and volumes"
            ),
            CleanupRule(
                id: "swiftpm-cache",
                displayName: "SwiftPM cache",
                root: home.appending(path: ".cache"),
                relativePaths: ["org.swift.swiftpm"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Packages can be fetched again"
            ),
            CleanupRule(
                id: "cocoapods-cache",
                displayName: "CocoaPods cache",
                root: library.appending(path: "Caches"),
                relativePaths: ["CocoaPods"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Pods can be fetched again"
            ),
            CleanupRule(
                id: "gradle-cache",
                displayName: "Gradle caches",
                root: home.appending(path: ".gradle"),
                relativePaths: ["caches"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Dependencies and build metadata can be recreated"
            ),
            CleanupRule(
                id: "go-build-cache",
                displayName: "Go build cache",
                root: home.appending(path: "Library/Caches"),
                relativePaths: ["go-build"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Go build output can be recreated"
            ),
            CleanupRule(
                id: "homebrew-downloads",
                displayName: "Homebrew downloads",
                root: library.appending(path: "Caches"),
                relativePaths: ["Homebrew/downloads"],
                category: .developerResources,
                risk: .safe,
                action: .permanentDelete,
                minimumAge: nil,
                explanation: "Formula downloads can be fetched again"
            )
        ]
    }
}

public struct DeveloperScanner: ResourceScanner {
    public let id: String
    private let base: RuntimeAwareScanner

    public init(
        id: String = "developer",
        home: URL,
        isRunning: @escaping @Sendable (String) async -> Bool
    ) {
        self.id = id
        base = RuntimeAwareScanner(
            id: id,
            base: RuleScanner(id: "developer-rules", rules: DeveloperRuleCatalog.rules(home: home)),
            blockers: [
                "orbstack-data": "dev.orbstack",
                "docker-data": "com.docker.docker"
            ],
            isRunning: isRunning
        )
    }

    public func scan(context: ScanContext) async -> ScannerResult {
        await base.scan(context: context)
    }
}
