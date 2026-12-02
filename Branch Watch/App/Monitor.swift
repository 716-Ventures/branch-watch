import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications
import WidgetKit

@MainActor
final class Monitor: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    @Published private(set) var reading = StatusCache.localReading() ?? .initial
    @Published private(set) var isRefreshing = false
    @Published private(set) var now = Date()
    @Published private(set) var notificationsEnabled = false
    @Published private(set) var loginStatus = SMAppService.mainApp.status
    @Published private(set) var preferencesMessage: String?
    @Published var watchedIDs: Set<String> {
        didSet { UserDefaults.standard.set(Array(watchedIDs), forKey: "watchedServiceIDs") }
    }

    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var lastLocalWidgetRequest: Date?
    private var previousHealth: StatusSnapshot?

    override init() {
        let saved = UserDefaults.standard.stringArray(forKey: "watchedServiceIDs")
        watchedIDs = Set(saved ?? GitHubService.defaultIDs)
        super.init()
        previousHealth = reading.snapshot
    }

    var state: WatchState { reading.state(at: now, timeout: StatusClient.appTimeout) }

    var services: [GitHubService] { reading.snapshot?.components ?? GitHubService.defaults }

    var watchedServices: [GitHubService] {
        let defaults = GitHubService.defaultIDs
        let selected = services.filter { watchedIDs.contains($0.id) }
        return defaults.compactMap { id in selected.first { $0.id == id } }
            + selected.filter { !defaults.contains($0.id) }
    }

    func start() {
        UNUserNotificationCenter.current().delegate = self
        timer = Timer.scheduledTimer(withTimeInterval: StatusClient.pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        timer?.tolerance = 10
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        Task { await loadPreferences() }
        refresh()
    }

    func refresh() {
        now = .now
        guard !isRefreshing else { return }
        isRefreshing = true
        Task {
            defer { isRefreshing = false }
            let previousReading = reading
            do {
                let snapshot = try await StatusClient.fetch()
                now = snapshot.checkedAt
                reading = StatusReading(snapshot: snapshot, failedAt: nil)
                if let previousHealth, notificationsEnabled {
                    for change in snapshot.changes(since: previousHealth, watching: watchedIDs) {
                        await send(change)
                    }
                }
                previousHealth = snapshot
            } catch {
                now = .now
                reading = StatusReading(snapshot: reading.snapshot, failedAt: now)
            }
            StatusCache.save(reading, share: true)
            let previousState = previousReading.state(at: now, timeout: StatusClient.appTimeout)
            let changed = previousState != state
                || previousReading.snapshot?.impactedServices != reading.snapshot?.impactedServices
                || previousReading.snapshot?.activeIncident != reading.snapshot?.activeIncident
                || (previousReading.failedAt == nil) != (reading.failedAt == nil)
            if changed || (previousReading.snapshot == nil && reading.snapshot != nil)
                || lastLocalWidgetRequest == nil {
                WidgetCenter.shared.reloadTimelines(ofKind: StatusClient.widgetKind)
                lastLocalWidgetRequest = now
            }
        }
    }

    func toggleWatch(_ id: String, enabled: Bool) {
        if enabled { watchedIDs.insert(id) } else { watchedIDs.remove(id) }
    }

    func loadPreferences() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notificationsEnabled = [.authorized, .provisional].contains(settings.authorizationStatus)
            && UserDefaults.standard.bool(forKey: "enableIncidentNotifications")
        loginStatus = SMAppService.mainApp.status
    }

    func setNotifications(_ enabled: Bool) async {
        preferencesMessage = nil
        if enabled {
            let center = UNUserNotificationCenter.current()
            do {
                guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                    preferencesMessage = "Allow Branch Watch notifications in System Settings."
                    return
                }
            } catch {
                preferencesMessage = error.localizedDescription
                return
            }
        }
        UserDefaults.standard.set(enabled, forKey: "enableIncidentNotifications")
        await loadPreferences()
    }

    func setLogin(_ enabled: Bool) {
        preferencesMessage = nil
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            preferencesMessage = error.localizedDescription
        }
        loginStatus = SMAppService.mainApp.status
    }

    private func send(_ change: StatusSnapshot.Change) async {
        let content = UNMutableNotificationContent()
        content.title = change.recovered ? "\(change.service.name) recovered" : "\(change.service.name) · \(change.service.health.title)"
        content.body = change.recovered ? "GitHub reports normal operation." : "GitHub reports a change to this service."
        content.sound = .default
        content.userInfo["url"] = (reading.snapshot?.activeIncident?.url ?? StatusClient.homepage).absoluteString
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        )
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let value = response.notification.request.content.userInfo["url"] as? String
        await MainActor.run {
            if let value, let url = URL(string: value) { NSWorkspace.shared.open(url) }
        }
    }
}
