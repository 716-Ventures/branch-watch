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

    var phase: String { status.replacingOccurrences(of: "_", with: " ").capitalized }
    var url: URL { StatusClient.incidentURL(id) ?? StatusClient.historyURL }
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

    static func watchedServices(in services: [GitHubService], ids: Set<String>) -> [GitHubService] {
        let selected = services.filter { ids.contains($0.id) }
        let defaults = GitHubService.defaultIDs
        return defaults.compactMap { id in selected.first { $0.id == id } }
            + selected.filter { !defaults.contains($0.id) }
    }

    var state: WatchState {
        let highestServiceRank = components.lazy.map(\.health.rank).max() ?? 0
        let incident = activeIncident
        if status.indicator == "critical" || highestServiceRank == ServiceHealth.outage.rank || incident?.impact == "critical" {
            return .outage
        }
        if ["major", "minor", "maintenance"].contains(status.indicator)
            || highestServiceRank > 0 || incident != nil {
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

    func destination(for state: WatchState) -> URL {
        guard state != .stale else { return StatusClient.homepage }
        return snapshot?.activeIncident?.url ?? StatusClient.homepage
    }

    func headline(for state: WatchState, compact: Bool = false) -> String {
        switch state {
        case .operational:
            return "All systems go"
        case .outage:
            return "Major outage"
        case .stale:
            if snapshot != nil { return "Status may be stale" }
            return failedAt != nil ? "Status unavailable" : "Checking status…"
        case .degraded:
            let affected = snapshot?.components.filter { $0.health.isDisruption }
            if let affected, affected.count == 1, let service = affected.first {
                return compact ? "\(service.name) degraded" : "\(service.name) is degraded"
            }
            return snapshot?.status.indicator == "maintenance" ? "Under maintenance" : "GitHub is degraded"
        }
    }
}
