import AppKit
import Foundation
import MacSweepCore

public actor LocalWorkspace: WorkspaceGateway {
    private struct SizeCacheKey: Hashable {
        let path: String
        let resourceIdentifier: String?
        let modificationDate: Date?
    }

    private var sizeCache: [SizeCacheKey: (logical: Int64, allocated: Int64)] = [:]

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
                if Task.isCancelled {
                    return nil
                }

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
                let bytes = cachedRecursiveBytes(
                    url: url,
                    resourceIdentifier: values?.fileResourceIdentifier.map(String.init(describing:)),
                    modificationDate: values?.contentModificationDate
                )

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

    private func cachedRecursiveBytes(
        url: URL,
        resourceIdentifier: String?,
        modificationDate: Date?
    ) -> Int64 {
        let key = SizeCacheKey(
            path: url.standardizedFileURL.path,
            resourceIdentifier: resourceIdentifier,
            modificationDate: modificationDate
        )

        if let cached = sizeCache[key] {
            return cached.allocated
        }

        let size = recursiveBytes(url)
        sizeCache[key] = size
        return size.allocated
    }

    private func recursiveBytes(_ root: URL) -> (logical: Int64, allocated: Int64) {
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: [
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey
            ],
            options: []
        ) else {
            return (0, 0)
        }

        var logical: Int64 = 0
        var allocated: Int64 = 0
        for case let child as URL in enumerator {
            if Task.isCancelled {
                break
            }

            let values = try? child.resourceValues(forKeys: [
                .isSymbolicLinkKey,
                .totalFileAllocatedSizeKey,
                .fileSizeKey
            ])
            guard values?.isSymbolicLink != true else {
                enumerator.skipDescendants()
                continue
            }

            logical += Int64(values?.fileSize ?? 0)
            allocated += Int64(values?.totalFileAllocatedSize ?? values?.fileSize ?? 0)
        }

        return (logical, allocated)
    }
}
