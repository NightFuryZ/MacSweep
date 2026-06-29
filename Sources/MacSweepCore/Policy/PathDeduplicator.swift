import Foundation

public enum PathDeduplicator {
    public static func leafOperations(from urls: [URL]) -> [URL] {
        let sortedPaths = Set(urls.map { $0.standardizedFileURL.path }).sorted()
        var acceptedPaths: [String] = []

        for path in sortedPaths
        where acceptedPaths.contains(where: { path.hasPrefix($0 + "/") }) == false {
            acceptedPaths.append(path)
        }

        return acceptedPaths.map(URL.init(fileURLWithPath:))
    }
}
