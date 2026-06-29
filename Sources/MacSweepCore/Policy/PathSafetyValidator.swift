import Foundation

public enum ValidatedEntryType: Sendable {
    case regularFile, directory, symbolicLink, other
}

public enum PathSafetyError: Error, Equatable {
    case protectedPath(String)
    case outsideAllowedRoot(String)
    case allowlistRoot(String)
    case symbolicLink(String)
}

public struct PathSafetyValidator: Sendable {
    private let protectedPaths: Set<String>

    public init(homeDirectory: URL) {
        protectedPaths = [
            "/",
            homeDirectory.standardizedFileURL.path,
            homeDirectory.appending(path: "Library").standardizedFileURL.path,
            "/Applications"
        ]
    }

    public func validate(
        path: URL,
        allowedRoot: URL,
        metadata: ValidatedEntryType
    ) throws {
        let candidate = path.standardizedFileURL.path
        let root = allowedRoot.standardizedFileURL.path

        guard protectedPaths.contains(candidate) == false else {
            throw PathSafetyError.protectedPath(candidate)
        }
        guard candidate != root else {
            throw PathSafetyError.allowlistRoot(candidate)
        }
        guard candidate.hasPrefix(root + "/") else {
            throw PathSafetyError.outsideAllowedRoot(candidate)
        }
        guard metadata != .symbolicLink else {
            throw PathSafetyError.symbolicLink(candidate)
        }
    }
}
