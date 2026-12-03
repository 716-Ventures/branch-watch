import XCTest

final class StatusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let actionsID = "br0l2tvcx85d"

    func testOperationalAndDegradedFollowReportedGitHubStatus() throws {
        let healthy = try snapshot(indicator: "none", service: "operational")
        let amber = try snapshot(indicator: "major", service: "partial_outage")
        XCTAssertEqual(healthy.state, .operational)
        XCTAssertEqual(amber.state, .degraded)
        XCTAssertEqual(amber.impactedServices.map(\.name), ["Actions"])
        XCTAssertEqual(StatusReading(snapshot: amber, failedAt: nil).headline(for: .degraded), "Actions is degraded")
    }

    func testMajorOutageCanAffectOneService() throws {
        let outage = try snapshot(indicator: "major", service: "major_outage")
        XCTAssertEqual(outage.state, .outage)
    }

    func testFailureAndAgePreserveLastKnownSnapshot() throws {
        let healthy = try snapshot(indicator: "none", service: "operational")
        let reading = StatusReading(snapshot: healthy, failedAt: nil)
        XCTAssertEqual(reading.state(at: now, timeout: 180), .operational)
        XCTAssertEqual(reading.state(at: now.addingTimeInterval(180), timeout: 180), .stale)

        let failure = StatusReading(snapshot: healthy, failedAt: now)
        XCTAssertEqual(failure.state(at: now, timeout: 180), .stale)
        XCTAssertEqual(failure.snapshot?.components.first?.health, .operational)
    }

    func testNotificationsOnlyForWatchedServiceTransitions() throws {
        let healthy = try snapshot(indicator: "none", service: "operational")
        let degraded = try snapshot(indicator: "minor", service: "degraded_performance")
        let unknown = try snapshot(indicator: "none", service: "new_future_state")
        let watched: Set<String> = [actionsID]

        XCTAssertTrue(degraded.changes(since: healthy, watching: []).isEmpty)
        XCTAssertTrue(degraded.changes(since: degraded, watching: watched).isEmpty)
        XCTAssertTrue(unknown.changes(since: degraded, watching: watched).isEmpty)
        XCTAssertEqual(degraded.changes(since: healthy, watching: watched).map(\.recovered), [false])
        XCTAssertEqual(healthy.changes(since: degraded, watching: watched).map(\.recovered), [true])
    }

    func testActiveIncidentPrioritizesImpactAndFiltersResolvedRecords() throws {
        let incidents = """
        [
          {"id":"old","name":"Resolved","status":"resolved","impact":"critical"},
          {"id":"investigating","name":"Issues","status":"investigating","impact":"minor"},
          {"id":"identified","name":"Actions outage","status":"identified","impact":"major","shortlink":"https://stspg.io/example"}
        ]
        """
        let feed = try snapshot(indicator: "none", service: "operational", incidents: incidents)
        XCTAssertEqual(feed.state, .degraded)
        XCTAssertEqual(feed.incidents.count, 2)
        XCTAssertEqual(feed.activeIncident?.id, "identified")
        XCTAssertEqual(feed.activeIncident?.url.absoluteString, "https://www.githubstatus.com/incidents/identified")
    }

    func testIncidentDestinationRequiresASingleIdentifier() {
        XCTAssertEqual(
            StatusClient.incidentURL("abc123")?.absoluteString,
            "https://www.githubstatus.com/incidents/abc123"
        )
        for invalid in ["", "../history", "abc%2f123", "abc?x=1", "abc#tag", "abc/123", "abcé", String(repeating: "a", count: 65)] {
            XCTAssertNil(StatusClient.incidentURL(invalid), invalid)
        }
        let incident = GitHubIncident(id: "../history", name: "Example", status: "identified", impact: "major")
        XCTAssertEqual(incident.url, StatusClient.historyURL)
    }

    func testFeedRejectsEmptyAndDuplicateComponents() {
        let service = #"{"id":"abc123","name":"Actions","status":"operational"}"#
        for components in ["[]", "[\(service),\(service)]"] {
            let feed = """
            {
              "status": {"indicator":"none", "description":"Example"},
              "components": \(components),
              "incidents": []
            }
            """
            XCTAssertThrowsError(try StatusClient.decode(Data(feed.utf8), checkedAt: now))
        }
    }

    func testWideWidgetPrioritizesAffectedWatchedServicesWhenSpaceIsLimited() {
        let defaults = GitHubService.defaults.map { GitHubService(id: $0.id, name: $0.name, health: .operational) }
        let extra = GitHubService(id: "pages", name: "Pages", health: .degraded)
        let snapshot = StatusSnapshot(
            checkedAt: now, status: .init(indicator: "minor", description: "Degraded"),
            components: Array(defaults.reversed()) + [extra], incidents: []
        )
        let reading = StatusReading(snapshot: snapshot, failedAt: nil)
        let widget = WidgetStatus(reading: reading, at: now, watching: Set(GitHubService.defaultIDs + [extra.id]))
        XCTAssertEqual(widget.services.map(\.id), [extra.id] + Array(GitHubService.defaultIDs.prefix(3)))

        let defaultSelection = WidgetStatus(reading: reading, at: now, watching: Set(GitHubService.defaultIDs))
        XCTAssertEqual(defaultSelection.services.map(\.id), GitHubService.defaultIDs)
        XCTAssertTrue(WidgetStatus(reading: reading, at: now, watching: []).services.isEmpty)
    }

    func testWideWidgetShowsLastKnownRowsWhenTheStatusIsStale() throws {
        let healthy = try snapshot(indicator: "none", service: "operational")
        let reading = StatusReading(snapshot: healthy, failedAt: now)
        let widget = WidgetStatus(reading: reading, at: now, watching: [actionsID])
        XCTAssertTrue(widget.showsLastKnownStatus)
        XCTAssertEqual(widget.services.first?.health, .operational)
        XCTAssertEqual(widget.detail, "Couldn’t reach GitHub Status")
        XCTAssertFalse(WidgetStatus(reading: .initial, at: now, watching: [actionsID]).showsLastKnownStatus)
    }

    private func snapshot(indicator: String, service: String, incidents: String = "[]") throws -> StatusSnapshot {
        try StatusClient.decode(Data("""
        {
          "status": {"indicator":"\(indicator)", "description":"Example"},
          "components": [
            {"id":"\(actionsID)", "name":"Actions", "status":"\(service)"},
            {"id":"placeholder", "name":"Visit www.githubstatus.com for more information", "status":"operational"}
          ],
          "incidents": \(incidents)
        }
        """.utf8), checkedAt: now)
    }
}
