import Foundation

enum StatusClient {
    static let homepage = URL(string: "https://www.githubstatus.com/")!
    static let historyURL = homepage.appending(path: "history")
    private static let endpoint = homepage.appending(path: "api/v2/summary.json")
    static let pollInterval: TimeInterval = 180
    static let appTimeout: TimeInterval = 12 * 60
    static let widgetTimeout: TimeInterval = 35 * 60
    static let widgetKind = "BranchWatchStatus"

    private struct Feed: Decodable {
        let status: StatusSnapshot.Rollup
        let components: [GitHubService]
        let incidents: [GitHubIncident]
    }

    private static let maximumResponseBytes = 1_048_576
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration)
    }()
    private static let redirectPolicy = RejectRedirects()

    private final class RejectRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest
        ) async -> URLRequest? {
            nil
        }
    }

    static func incidentURL(_ id: String) -> URL? {
        guard (1...64).contains(id.utf8.count),
              id.utf8.allSatisfy({ (48...57).contains($0) || (97...122).contains($0) }) else { return nil }
        return homepage.appending(path: "incidents").appending(path: id)
    }

    static func refresh(lastKnown: StatusSnapshot?) async -> StatusReading {
        do {
            return StatusReading(snapshot: try await fetch(), failedAt: nil)
        } catch {
            return StatusReading(snapshot: lastKnown, failedAt: .now)
        }
    }

    private static func fetch() async throws -> StatusSnapshot {
        let request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData)
        let (bytes, response) = try await session.bytes(for: request, delegate: redirectPolicy)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse, http.url == endpoint,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard response.expectedContentLength <= maximumResponseBytes else {
            throw URLError(.dataLengthExceedsMaximum)
        }

        var data = Data()
        if response.expectedContentLength > 0 {
            data.reserveCapacity(Int(response.expectedContentLength))
        }
        for try await byte in bytes {
            guard data.count < maximumResponseBytes else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return try decode(data, checkedAt: .now)
    }

    static func decode(_ data: Data, checkedAt: Date) throws -> StatusSnapshot {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        let components = feed.components.filter { !$0.name.hasPrefix("Visit www.githubstatus.com") }
        guard !components.isEmpty, Set(components.map(\.id)).count == components.count else {
            throw URLError(.cannotParseResponse)
        }
        return StatusSnapshot(
            checkedAt: checkedAt,
            status: feed.status,
            components: components,
            incidents: feed.incidents.filter { !["resolved", "postmortem"].contains($0.status) }
        )
    }
}
