import Foundation
@testable import MacSweepCore

enum FixtureError: Error {
    case missing
    case denied
}

actor ScannerFileSystem: ScanFileSystem {
    enum Node {
        case directory(bytes: Int64)
        case file(bytes: Int64)
        case symbolicLink
    }

    private let nodes: [String: Node]
    private let modificationDates: [String: Date?]
    private let inspectionErrors: [String: FixtureError]

    private init(
        nodes: [String: Node],
        modificationDates: [String: Date?],
        inspectionErrors: [String: FixtureError]
    ) {
        self.nodes = nodes
        self.modificationDates = modificationDates
        self.inspectionErrors = inspectionErrors
    }

    static func fixture(
        _ nodes: [String: Node],
        modificationDates: [String: Date?] = [:],
        inspectionErrors: [String: FixtureError] = [:]
    ) -> ScannerFileSystem {
        ScannerFileSystem(
            nodes: nodes,
            modificationDates: modificationDates,
            inspectionErrors: inspectionErrors
        )
    }

    func inspect(_ url: URL) throws -> ScanEntry? {
        if let error = inspectionErrors[url.path] {
            throw error
        }
        guard let node = nodes[url.path] else { return nil }

        let bytes: Int64
        let type: String
        switch node {
        case .directory(let value):
            bytes = value
            type = "directory"
        case .file(let value):
            bytes = value
            type = "regularFile"
        case .symbolicLink:
            bytes = 0
            type = "symbolicLink"
        }

        let modificationDate = modificationDates[url.path] ?? .distantPast
        return ScanEntry(
            fingerprint: FileFingerprint(
                canonicalPath: url.path,
                resourceIdentifier: url.path,
                modificationDate: modificationDate,
                fileType: type
            ),
            logicalBytes: bytes,
            allocatedBytes: bytes,
            modificationDate: modificationDate
        )
    }

    func children(of url: URL) -> [URL] {
        let prefix = url.standardizedFileURL.path + "/"
        return nodes.keys.filter { path in
            guard path.hasPrefix(prefix) else { return false }
            return path.dropFirst(prefix.count).contains("/") == false
        }.sorted().map(URL.init(fileURLWithPath:))
    }
}

extension FileFingerprint {
    static func fixture(_ path: String) -> FileFingerprint {
        FileFingerprint(
            canonicalPath: path,
            resourceIdentifier: path,
            modificationDate: .distantPast,
            fileType: "directory"
        )
    }
}

extension ScanEntry {
    static func fixture(bytes: Int64) -> ScanEntry {
        ScanEntry(
            fingerprint: .fixture("fixture"),
            logicalBytes: bytes,
            allocatedBytes: bytes,
            modificationDate: .distantPast
        )
    }
}
