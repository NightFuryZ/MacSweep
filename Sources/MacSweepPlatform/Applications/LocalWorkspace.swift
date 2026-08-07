import AppKit
import Foundation
import MacSweepCore

public actor LocalWorkspace: WorkspaceGateway {
    private let fileSystem: LocalFileSystem

    public init(fileSystem: LocalFileSystem = LocalFileSystem()) {
        self.fileSystem = fileSystem
    }

    public func installedApplications(in roots: [URL]) async -> [InstalledApplication] {
        let runningIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))

        var installedApplications: [InstalledApplication] = []
        for root in roots {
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

            for url in urls {
                if Task.isCancelled {
                    return installedApplications
                }

                guard url.pathExtension == "app" else { continue }
                guard let bundle = Bundle(url: url), let bundleIdentifier = bundle.bundleIdentifier else {
                    continue
                }

                let values = try? url.resourceValues(forKeys: [
                    .fileResourceIdentifierKey,
                    .contentModificationDateKey
                ])

                let displayName = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: kCFBundleNameKey as String) as? String)
                    ?? url.deletingPathExtension().lastPathComponent
                let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
                let isSystemApplication = url.standardizedFileURL.path.hasPrefix("/System/")
                let snapshot: FileTreeSnapshot?
                if isSystemApplication {
                    snapshot = nil
                } else {
                    snapshot = try? await fileSystem.recursiveSnapshot(of: url)
                }
                let shallowFingerprint = FileFingerprint(
                    canonicalPath: url.standardizedFileURL.path,
                    resourceIdentifier: values?.fileResourceIdentifier.map(String.init(describing:)),
                    modificationDate: values?.contentModificationDate,
                    fileType: "directory"
                )

                installedApplications.append(InstalledApplication(
                    url: url,
                    displayName: displayName,
                    bundleIdentifier: bundleIdentifier,
                    version: version,
                    isRunning: runningIDs.contains(bundleIdentifier),
                    isRemovable: isSystemApplication == false &&
                        snapshot?.fingerprint.fileType == FileEntryType.directory.rawValue,
                    allowedRoot: root,
                    fingerprint: snapshot?.fingerprint ?? shallowFingerprint,
                    bytes: snapshot?.allocatedBytes ?? 0
                ))
            }
        }
        return installedApplications
    }

    public func isApplicationRunning(bundleIdentifier: String) async -> Bool {
        NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == bundleIdentifier
        }
    }

}
