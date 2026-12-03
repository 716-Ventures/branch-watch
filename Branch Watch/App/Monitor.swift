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
    @Published private(set) var watchedIDs: Set<String> {
        didSet { UserDefaults.standard.set(Array(watchedIDs), forKey: "watchedServiceIDs") }
    }

    private var timer: Timer?
    private var wakeObserver: NSObjectProtocol?
    private var hasRequestedWidgetReload = false

    override init() {
        let saved = UserDefaults.standard.stringArray(forKey: "watchedServiceIDs")
        watchedIDs = Set(saved ?? GitHubService.defaultIDs)
        super.init()
    }

    var state: WatchState { reading.state(at: now, timeout: StatusClient.appTimeout) }

    var services: [GitHubService] { reading.snapshot?.components ?? GitHubService.defaults }

    var watchedServices: [GitHubService] {
        StatusSnapshot.watchedServices(in: services, ids: watchedIDs)
    }

    func start() {
        guard timer == nil else { return }
        StatusCache.shareWatchedIDs(watchedIDs)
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
        guard !isRefreshing else { return }
        now = .now
        isRefreshing = true
        Task {
            defer { isRefreshing = false }
            let previous = reading
            let latest = await StatusClient.refresh(lastKnown: previous.snapshot)
            now = latest.failedAt ?? latest.snapshot?.checkedAt ?? .now
            reading = latest
            StatusCache.save(latest, share: true)
            reloadWidgetIfNeeded(previous: previous, latest: latest)

            guard latest.failedAt == nil, notificationsEnabled,
                  let snapshot = latest.snapshot, let previousSnapshot = previous.snapshot else { return }
            for change in snapshot.changes(since: previousSnapshot, watching: watchedIDs) {
                await send(change, incidentID: snapshot.activeIncident?.id)
            }
        }
    }

    private func reloadWidgetIfNeeded(previous: StatusReading, latest: StatusReading) {
        let widgetWatchIDs = StatusCache.sharedWatchedIDs() ?? Set(GitHubService.defaultIDs)
        let before = WidgetStatus(reading: previous, at: now, watching: widgetWatchIDs)
        let after = WidgetStatus(reading: latest, at: now, watching: widgetWatchIDs)
        guard !hasRequestedWidgetReload || before != after else { return }
        WidgetCenter.shared.reloadTimelines(ofKind: StatusClient.widgetKind)
        hasRequestedWidgetReload = true
    }

    func toggleWatch(_ id: String, enabled: Bool) {
        guard watchedIDs.contains(id) != enabled else { return }
        if enabled { watchedIDs.insert(id) } else { watchedIDs.remove(id) }
        if StatusCache.shareWatchedIDs(watchedIDs) {
            WidgetCenter.shared.reloadTimelines(ofKind: StatusClient.widgetKind)
        }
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

    private func send(_ change: StatusSnapshot.Change, incidentID: String?) async {
        let content = UNMutableNotificationContent()
        content.title = change.recovered ? "\(change.service.name) recovered" : "\(change.service.name) · \(change.service.health.title)"
        content.body = change.recovered ? "GitHub reports normal operation." : "GitHub reports a change to this service."
        content.sound = .default
        if !change.recovered, let incidentID {
            content.userInfo["incidentID"] = incidentID
        }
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
        let incidentID = response.notification.request.content.userInfo["incidentID"] as? String
        let destination = incidentID.flatMap(StatusClient.incidentURL) ?? StatusClient.homepage
        await MainActor.run { _ = NSWorkspace.shared.open(destination) }
    }
}
