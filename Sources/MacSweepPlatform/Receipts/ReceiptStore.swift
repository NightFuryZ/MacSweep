import Foundation
import MacSweepCore

public actor ReceiptStore {
    private let directory: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directory: URL) {
        self.directory = directory
        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    public func write(_ receipt: CleanupReceipt) throws -> URL {
        try FileManager.default.createDirectory(
            at: directory,
            withIntermediateDirectories: true
        )
        let destination = directory
            .appending(path: receipt.id.uuidString)
            .appendingPathExtension("json")
        try encoder.encode(receipt).write(to: destination, options: .atomic)
        return destination
    }

    public func readAll() -> [CleanupReceipt] {
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil
        )) ?? []

        return urls
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else {
                    return nil
                }
                return try? decoder.decode(CleanupReceipt.self, from: data)
            }
            .sorted { $0.report.completedAt > $1.report.completedAt }
    }
}
