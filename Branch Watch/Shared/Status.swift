import Foundation

enum ServiceHealth: String, Codable {
    case operational
    case degraded = "degraded_performance"
    case partial = "partial_outage"
    case outage = "major_outage"
    case maintenance = "under_maintenance"
    case unknown

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        self = Self(rawValue: value) ?? .unknown
    }

    var title: String {
        switch self {
        case .operational: "Operational"
        case .degraded: "Degraded"
        case .partial: "Partial outage"
        case .outage: "Major outage"
        case .maintenance: "Maintenance"
        case .unknown: "Status unknown"
        }
    }

    var rank: Int {
        switch self {
        case .outage: 4
        case .partial: 3
        case .degraded: 2
        case .maintenance: 1
        case .operational, .unknown: 0
        }
    }

    var isDisruption: Bool { rank >= 2 }
}

enum WatchState: String, CaseIterable {
    case operational, degraded, outage, stale
}

struct GitHubService: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let health: ServiceHealth

    enum CodingKeys: String, CodingKey {
        case id, name
        case health = "status"
    }

    static let defaultIDs = ["8l4ygp009s5s", "hhtssxt0f5v2", "br0l2tvcx85d", "brv1bkgrwx7q"]
    static let defaults = zip(defaultIDs, ["Git Operations", "Pull Requests", "Actions", "API Requests"])
        .map { Self(id: $0.0, name: $0.1, health: .unknown) }
}

struct GitHubIncident: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let status: String
    let impact: String
    let shortlink: URL?

    var phase: String { status.replacingOccurrences(of: "_", with: " ").capitalized }
    var url: URL { shortlink?.scheme == "https" ? shortlink ?? StatusClient.historyURL : StatusClient.historyURL }
}

struct StatusSnapshot: Codable, Equatable {
    struct Rollup: Codable, Equatable {
        let indicator: String
        let description: String
    }

    let checkedAt: Date
    let status: Rollup
    let components: [GitHubService]
    let incidents: [GitHubIncident]

    var activeIncident: GitHubIncident? {
        let priority = ["critical": 3, "major": 2, "minor": 1]
        return incidents.max { priority[$0.impact, default: 0] < priority[$1.impact, default: 0] }
    }

    var impactedServices: [GitHubService] {
        components.filter { $0.health.isDisruption }.sorted { $0.health.rank > $1.health.rank }
    }

    var state: WatchState {
        if status.indicator == "critical" || impactedServices.first?.health == .outage || activeIncident?.impact == "critical" {
            return .outage
        }
        if ["major", "minor", "maintenance"].contains(status.indicator)
            || components.contains(where: { $0.health.rank > 0 }) || activeIncident != nil {
            return .degraded
        }
        return status.indicator == "none" ? .operational : .stale
    }

    struct Change: Equatable {
        let service: GitHubService
        let recovered: Bool
    }

    func changes(since previous: Self, watching ids: Set<String>) -> [Change] {
        let oldHealth = previous.components.reduce(into: [String: ServiceHealth]()) { $0[$1.id] = $1.health }
        return components.compactMap { service in
            guard ids.contains(service.id), let before = oldHealth[service.id], before != service.health,
                  before != .unknown, service.health != .unknown else { return nil }
            let recovered = before.isDisruption && service.health == .operational
            guard recovered || service.health.isDisruption else { return nil }
            return Change(service: service, recovered: recovered)
        }
    }
}

struct StatusReading: Codable, Equatable {
    let snapshot: StatusSnapshot?
    let failedAt: Date?

    static let initial = Self(snapshot: nil, failedAt: nil)

    func state(at now: Date, timeout: TimeInterval) -> WatchState {
        guard let snapshot, failedAt == nil, now.timeIntervalSince(snapshot.checkedAt) < timeout else { return .stale }
        return snapshot.state
    }

    func headline(for state: WatchState, compact: Bool = false) -> String {
        switch state {
        case .operational:
            "All systems go"
        case .outage:
            "Major outage"
        case .stale:
            snapshot != nil ? "Status may be stale" : failedAt != nil ? "Status unavailable" : "Checking status…"
        case .degraded:
            if let service = snapshot?.impactedServices.first, snapshot?.impactedServices.count == 1 {
                compact ? "\(service.name) degraded" : "\(service.name) is degraded"
            } else if snapshot?.status.indicator == "maintenance" {
                "Under maintenance"
            } else {
                "GitHub is degraded"
            }
        }
    }
}

enum StatusClient {
    static let homepage = URL(string: "https://www.githubstatus.com/")!
    static let historyURL = homepage.appending(path: "history")
    static let endpoint = homepage.appending(path: "api/v2/summary.json")
    static let pollInterval: TimeInterval = 180
    static let appTimeout: TimeInterval = 12 * 60
    static let widgetTimeout: TimeInterval = 35 * 60
    static let widgetKind = "BranchWatchStatus"

    private struct Feed: Decodable {
        let status: StatusSnapshot.Rollup
        let components: [GitHubService]
        let incidents: [GitHubIncident]
    }

    static func fetch() async throws -> StatusSnapshot {
        let request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try decode(data, checkedAt: .now)
    }

    static func decode(_ data: Data, checkedAt: Date) throws -> StatusSnapshot {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        return StatusSnapshot(
            checkedAt: checkedAt,
            status: feed.status,
            components: feed.components.filter { !$0.name.hasPrefix("Visit www.githubstatus.com") },
            incidents: feed.incidents.filter { !["resolved", "postmortem"].contains($0.status) }
        )
    }
}

enum StatusCache {
    private static let key = "githubStatusReading"
    private static var file: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "BranchWatchAppGroup") as? String,
              !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
            .appending(path: "status.json")
    }

    static func sharedReading() -> StatusReading? {
        guard let file, let data = try? Data(contentsOf: file) else { return nil }
        return decode(data)
    }

    static func localReading() -> StatusReading? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return decode(data)
    }

    static func save(_ reading: StatusReading, share: Bool = false) {
        guard let data = try? JSONEncoder().encode(reading) else { return }
        UserDefaults.standard.set(data, forKey: key)
        if share, let file {
            try? data.write(to: file, options: .atomic)
        }
    }

    private static func decode(_ data: Data) -> StatusReading? {
        try? JSONDecoder().decode(StatusReading.self, from: data)
    }
}
