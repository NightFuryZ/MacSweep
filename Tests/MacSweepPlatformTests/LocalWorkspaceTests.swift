import Foundation
import Testing
@testable import MacSweepPlatform

@Test func removableApplicationIncludesRecursiveFingerprint() async throws {
    let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let app = root.appending(path: "Fixture.app")
    defer { try? FileManager.default.removeItem(at: root) }

    try makeApplication(at: app)

    let applications = await LocalWorkspace().installedApplications(in: [root])
    let installed = try #require(applications.first)

    #expect(installed.isRemovable)
    #expect(installed.fingerprint.descendantSignature?.isEmpty == false)
}

@Test func symlinkedApplicationIsNeverRemovable() async throws {
    let fixtureRoot = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    let applicationRoot = fixtureRoot.appending(path: "Applications")
    let target = fixtureRoot.appending(path: "Targets/Fixture.app")
    let linkedApp = applicationRoot.appending(path: "Linked.app")
    defer { try? FileManager.default.removeItem(at: fixtureRoot) }

    try makeApplication(at: target)
    try FileManager.default.createDirectory(at: applicationRoot, withIntermediateDirectories: true)
    try FileManager.default.createSymbolicLink(at: linkedApp, withDestinationURL: target)

    let applications = await LocalWorkspace().installedApplications(in: [applicationRoot])
    let installed = try #require(applications.first)

    #expect(installed.url.standardizedFileURL == linkedApp.standardizedFileURL)
    #expect(installed.isRemovable == false)
    #expect(installed.fingerprint.fileType == FileEntryType.symbolicLink.rawValue)
}

private func makeApplication(at app: URL) throws {
    let contents = app.appending(path: "Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    let info: [String: Any] = [
        "CFBundleIdentifier": "dev.fixture.app",
        "CFBundleName": "Fixture"
    ]
    let plist = try PropertyListSerialization.data(
        fromPropertyList: info,
        format: .xml,
        options: 0
    )
    try plist.write(to: contents.appending(path: "Info.plist"))
    try Data([1, 2, 3]).write(to: contents.appending(path: "payload"))
}
