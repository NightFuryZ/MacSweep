import AppKit
import Foundation
import MacSweepCore

public struct LocalWorkspace: WorkspaceGateway {
    public init() {}

    public func installedApplications(in roots: [URL]) async -> [InstalledApplication] {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        return roots.flatMap { root in
            let urls = (try? FileManager.default.contentsOfDirectory(
                at: root,
                includingPropertiesForKeys: [
                    .fileResourceIdentifierKey,
                    .contentModificationDateKey,
                    .isSymbolicLinkKey,
                    .totalFileAllocatedSizeKey,
                    .fileSizeKey,
                    .isDirectoryKey,
                    .isRegularFileKey
                ],
                options: [.skipsHiddenFiles]
            )) ?? []

            let applications: [InstalledApplication] = urls.compactMap { url in
                guard url.pathExtension == "app" else { return nil }
                guard let bundle = Bundle(url: url), let bundleIdentifier = bundle.bundleIdentifier else {
                    return nil
                }

                let values = try? url.resourceValues(forKeys: [
                    .fileResourceIdentifierKey,
                    .contentModificationDateKey
                ])

                let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                let bytes = recursiveBytes(url)

                return InstalledApplication(
                    url: url,
                    displayName: displayName,
                    bundleIdentifier: bundleIdentifier,
                    version: version,
                    isRunning: runningIDs.contains(bundleIdentifier),
                    isRemovable: url.path.hasPrefix("/System/") == false,
                    allowedRoot: root,
                    fingerprint: FileFingerprint(
                        canonicalPath: url.standardizedFileURL.path,
                        resourceIdentifier: values?.fileResourceIdentifier.map(String.init(describing:)),
                        modificationDate: values?.contentModificationDate,
                        fileType: "directory"
                    ),
                    bytes: bytes
                )
            }

            return applications
        }
    }

    public func isApplicationRunning(bundleIdentifier: String) async -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == bundleIdentifier
        }
    }

    private func recursiveBytes(_ root: URL) -> Int64 {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey
            ],
            options: []
        ) else {
            return 0
        }

        var total: Int64 = 0
        for case let child as URL in enumerator {
            let values = try? child.resourceValues(forKeys: [
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey
            ])
            guard values?.isSymbolicLink != true else {
                enumerator.skipDescendants()
                continue
            }

            total += Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
        }

        return total
    }
}
