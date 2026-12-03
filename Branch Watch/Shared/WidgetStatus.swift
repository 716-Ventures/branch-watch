import Foundation

struct WidgetStatus: Equatable {
    let state: WatchState
    let headline: String
    let compactHeadline: String
    let detail: String
    let destination: URL
    let services: [GitHubService]
    let showsLastKnownStatus: Bool

    init(reading: StatusReading, at date: Date, watching ids: Set<String>) {
        let state = reading.state(at: date, timeout: StatusClient.widgetTimeout)
        self.state = state
        headline = reading.headline(for: state)
        compactHeadline = reading.headline(for: state, compact: true)
        destination = reading.destination(for: state)
        let snapshot = reading.snapshot
        showsLastKnownStatus = state == .stale && snapshot != nil

        let watched = StatusSnapshot.watchedServices(in: snapshot?.components ?? GitHubService.defaults, ids: ids)
        // Keep the usual order when possible, but surface affected services if space is limited.
        let prioritized = watched.count > 4
            ? watched.filter { $0.health.isDisruption } + watched.filter { !$0.health.isDisruption }
            : watched
        services = Array(prioritized.prefix(4))

        switch state {
        case .stale:
            if reading.failedAt != nil {
                detail = "Couldn’t reach GitHub Status"
            } else {
                detail = snapshot == nil ? "Getting the latest from GitHub" : "Waiting for a fresh update"
            }
        case .operational:
            detail = "No active incidents"
        case .degraded, .outage:
            detail = snapshot?.activeIncident?.name ?? snapshot?.status.description ?? "See GitHub Status for details"
        }
    }
}
