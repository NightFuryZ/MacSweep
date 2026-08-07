import Foundation
import Testing
import MacSweepCore

@Test func safeCacheIsSelectedForPermanentDeletion() {
    let decision = CleanupPolicy.decision(for: .safe, proposedAction: .permanentDelete)
    #expect(decision.isSelectedByDefault)
    #expect(decision.requiresRiskAcknowledgement == false)
}

@Test func reviewAndRiskyCandidatesAreNeverSelectedByDefault() {
    let review = CleanupPolicy.decision(for: .review, proposedAction: .moveToTrash)
    let risky = CleanupPolicy.decision(for: .risky, proposedAction: .moveToTrash)
    #expect(review.isSelectedByDefault == false)
    #expect(risky.isSelectedByDefault == false)
    #expect(risky.requiresRiskAcknowledgement)
}

@Test func riskyPermanentDeletionRequiresAcknowledgement() {
    let decision = CleanupPolicy.decision(for: .risky, proposedAction: .permanentDelete)
    #expect(decision.action == .permanentDelete)
    #expect(decision.isSelectedByDefault == false)
    #expect(decision.requiresRiskAcknowledgement)
}

@Test func policyDecisionRoundTripsThroughJSON() throws {
    let original = PolicyDecision(
        action: .moveToTrash,
        isSelectedByDefault: false,
        requiresRiskAcknowledgement: true
    )

    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(PolicyDecision.self, from: data)

    #expect(decoded == original)
    #expect(Set([decoded]).contains(original))
}

@Test func fileFingerprintDecodesLegacyPayloadWithoutDescendantSignature() throws {
    let data = Data(
        #"{"canonicalPath":"/tmp/cache","resourceIdentifier":null,"modificationDate":null,"fileType":"directory"}"#.utf8
    )

    let fingerprint = try JSONDecoder().decode(FileFingerprint.self, from: data)

    #expect(fingerprint.canonicalPath == "/tmp/cache")
    #expect(fingerprint.descendantSignature == nil)
}

@Test func decodingRejectsMisalignedCandidateLocations() throws {
    let malformed = EncodedCleanupCandidate(
        id: UUID(),
        displayName: "Cache",
        category: .cachesAndLogs,
        resourceKind: "directory",
        urls: [URL(fileURLWithPath: "/tmp/cache")],
        allowedRoots: [],
        logicalBytes: 1,
        allocatedBytes: 1,
        evidence: [],
        bundleIdentifier: nil,
        risk: .safe,
        proposedAction: .permanentDelete,
        isSelectedByDefault: true,
        fingerprints: [
            FileFingerprint(
                canonicalPath: "/tmp/cache",
                resourceIdentifier: nil,
                modificationDate: nil,
                fileType: "directory"
            )
        ],
        permissionStatus: .available
    )
    let data = try JSONEncoder().encode(malformed)

    do {
        _ = try JSONDecoder().decode(CleanupCandidate.self, from: data)
        Issue.record("Expected decoding to reject misaligned candidate locations")
    } catch DecodingError.dataCorrupted {
        // Expected programmer-external malformed data to fail decoding.
    } catch {
        Issue.record("Expected DecodingError.dataCorrupted, got \(error)")
    }
}

@Test func availablePermissionRestoresPolicyDefaultSelection() {
    let url = URL(fileURLWithPath: "/tmp/cache")
    let candidate = CleanupCandidate(
        id: UUID(),
        displayName: "Cache",
        category: .cachesAndLogs,
        resourceKind: "directory",
        urls: [url],
        allowedRoots: [URL(fileURLWithPath: "/tmp")],
        logicalBytes: 1,
        allocatedBytes: 1,
        evidence: [],
        bundleIdentifier: nil,
        risk: .safe,
        proposedAction: .permanentDelete,
        isSelectedByDefault: true,
        fingerprints: [
            FileFingerprint(
                canonicalPath: url.path,
                resourceIdentifier: nil,
                modificationDate: nil,
                fileType: "directory"
            )
        ],
        permissionStatus: .available
    )

    let blocked = candidate.withPermissionStatus(.blocked)
    let restored = blocked.withPermissionStatus(.available)

    #expect(blocked.isSelectedByDefault == false)
    #expect(restored.isSelectedByDefault)
}

private struct EncodedCleanupCandidate: Encodable {
    let id: UUID
    let displayName: String
    let category: ResourceCategory
    let resourceKind: String
    let urls: [URL]
    let allowedRoots: [URL]
    let logicalBytes: Int64
    let allocatedBytes: Int64
    let evidence: [DiscoveryEvidence]
    let bundleIdentifier: String?
    let risk: RiskLevel
    let proposedAction: CleanupAction
    let isSelectedByDefault: Bool
    let fingerprints: [FileFingerprint]
    let permissionStatus: PermissionStatus
}
