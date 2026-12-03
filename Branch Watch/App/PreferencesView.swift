import ServiceManagement
import SwiftUI

struct PreferencesView: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var updates: AppUpdates

    var body: some View {
        Form {
            Section("General") {
                Toggle("Launch at login", isOn: Binding(
                    get: { monitor.loginStatus == .enabled || monitor.loginStatus == .requiresApproval },
                    set: monitor.setLogin
                ))
                if monitor.loginStatus == .requiresApproval {
                    Button("Open Login Items Settings") { SMAppService.openSystemSettingsLoginItems() }
                }
                Toggle("Notify me when a watched service degrades or recovers", isOn: Binding(
                    get: { monitor.notificationsEnabled },
                    set: { enabled in Task { await monitor.setNotifications(enabled) } }
                ))
                if let message = monitor.preferencesMessage {
                    Text(message).font(.callout).foregroundStyle(.secondary)
                }
            }
            Section("Software updates") {
                Toggle("Check for updates automatically", isOn: Binding(
                    get: { updates.automaticallyChecksForUpdates },
                    set: updates.setAutomaticChecks
                ))
                .toggleStyle(.switch)
            }
            Section("Watched services") {
                ForEach(monitor.services) { service in
                    Toggle(service.name, isOn: Binding(
                        get: { monitor.watchedIDs.contains(service.id) },
                        set: { monitor.toggleWatch(service.id, enabled: $0) }
                    ))
                }
            }
            Section("Desktop widget") {
                Text("Control-click your desktop and choose Edit Widgets. Search for Branch Watch.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 480, height: 540)
    }
}
