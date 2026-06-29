import Foundation

public enum ValidatedEntryType: Sendable {
    case regularFile, directory, symbolicLink, other
}

public enum PathSafetyError: Error, Equatable, Sendable {
    case protectedPath(String)
    case outsideAllowedRoot(String)
    case allowlistRoot(String)
    case symlinkedAllowedRoot(String)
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
        let resolvedCandidate = path.resolvingSymlinksInPath().standardizedFileURL.path
        let resolvedRoot = allowedRoot.resolvingSymlinksInPath().standardizedFileURL.path

        guard protectedPaths.isDisjoint(with: [candidate, resolvedCandidate, root]) else {
            throw PathSafetyError.protectedPath(candidate)
        }
        guard candidate != root else {
            throw PathSafetyError.allowlistRoot(candidate)
        }
        guard root == resolvedRoot else {
            throw PathSafetyError.symlinkedAllowedRoot(root)
        }
        guard Self.isDescendant(candidate, of: root),
              Self.isDescendant(resolvedCandidate, of: resolvedRoot) else {
            throw PathSafetyError.outsideAllowedRoot(candidate)
        }
        guard metadata != .symbolicLink else {
            throw PathSafetyError.symbolicLink(candidate)
        }
    }

    private static func isDescendant(_ candidate: String, of root: String) -> Bool {
        candidate.hasPrefix(root == "/" ? root : root + "/") && candidate != root
    }
}
