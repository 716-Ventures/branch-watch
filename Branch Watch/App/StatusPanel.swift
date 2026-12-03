import SwiftUI

struct StatusPanel: View {
    @ObservedObject var monitor: Monitor
    @ObservedObject var playback: MascotPlayback
    @ObservedObject var updates: AppUpdates
    let showSettings: () -> Void
    let checkForUpdates: () -> Void
    let closePanel: () -> Void
    @State private var showsOptions = false
    @FocusState private var settingsIsFocused: Bool
    private let optionsWidth: CGFloat = 156

    private var state: WatchState { monitor.state }
    private var palette: BranchPalette { BranchPalette(state) }
    private var reading: StatusReading { monitor.reading }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            hero.padding(.top, 10)
            summary.padding(.top, 11)
            serviceSection.padding(.top, 15)
            footer.padding(.top, 19)
        }
        .padding(.horizontal, 14)
        .padding(.top, 13)
        .padding(.bottom, 14)
        .frame(width: MenuPanel.contentSize.width, height: MenuPanel.contentSize.height, alignment: .topLeading)
        .background(Color(hex: 0x181326))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityHidden(showsOptions)
        .overlayPreferenceValue(OptionsAnchor.self) { anchor in
            if showsOptions, let anchor {
                GeometryReader { geometry in
                    let gear = geometry[anchor]
                    ZStack(alignment: .topLeading) {
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .onTapGesture { showsOptions = false }
                            .accessibilityHidden(true)
                        optionsMenu.offset(x: gear.maxX - optionsWidth, y: gear.maxY + 4)
                    }
                }
            }
        }
        .foregroundStyle(BranchPalette.ink)
        .environment(\.colorScheme, .dark)
        .onExitCommand {
            if showsOptions { showsOptions = false } else { closePanel() }
        }
        .onChange(of: playback.isVisible) { _, visible in
            if !visible { showsOptions = false }
        }
    }

    private var header: some View {
        HStack(spacing: 9) {
            BranchMark(ink: BranchPalette.link)
                .frame(width: 18, height: 22)
                .frame(width: 27, height: 27)
                .background(BranchPalette.control, in: RoundedRectangle(cornerRadius: 8))
            Text("Branch Watch")
                .font(.system(size: 17, weight: .semibold))
            Spacer()
            HStack(spacing: 4) {
                control(
                    monitor.isRefreshing ? "ellipsis" : "arrow.clockwise",
                    title: "Refresh Now",
                    action: monitor.refresh
                )
                .keyboardShortcut("r")
                .disabled(monitor.isRefreshing)
                control("gearshape", title: "Branch Watch options") {
                    showsOptions.toggle()
                }
                .anchorPreference(key: OptionsAnchor.self, value: .bounds) { $0 }
            }
        }
        .frame(height: 29)
        .padding(.horizontal, 2)
    }

    // Keep the options in the status panel so app activation cannot cancel native menu tracking.
    private var optionsMenu: some View {
        VStack(spacing: 3) {
            option("Settings…") {
                showsOptions = false
                showSettings()
            }
            .keyboardShortcut(",")
            .focused($settingsIsFocused)
            option("Check for Updates…") {
                showsOptions = false
                checkForUpdates()
            }
            .disabled(!updates.canCheckForUpdates)
            .foregroundStyle(updates.canCheckForUpdates ? BranchPalette.ink : BranchPalette.muted)
            Divider()
            option("Quit Branch Watch") { NSApp.terminate(nil) }
                .keyboardShortcut("q")
        }
        .padding(5)
        .frame(width: optionsWidth)
        .branchSurface(BranchPalette.tile, border: BranchPalette.border, radius: 9)
        .shadow(color: .black.opacity(0.3), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Branch Watch options")
        .onAppear { settingsIsFocused = true }
    }

    private struct OptionsAnchor: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }

        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = value ?? nextValue()
        }
    }

    private func option(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                .padding(.horizontal, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func control(_ symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: 26, height: 28)
                .background(BranchPalette.control, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .help(title)
    }

    private var hero: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(palette.accent).frame(width: 7, height: 7)
                    Text("GITHUB STATUS")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                }
                .foregroundStyle(palette.accent)
                Text(reading.headline(for: state))
                    .font(.system(size: 23, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .padding(.top, 6)
                Spacer(minLength: 4)
                Text(heroDetail)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            AnimatedBranchMascot(state: state, isPlaying: playback.isVisible)
                .frame(width: 90, height: 79)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 16)
        .frame(height: 111)
        .branchSurface(palette.background, border: palette.border, radius: 15)
        .accessibilityElement(children: .combine)
    }

    private var heroDetail: String {
        switch state {
        case .operational: "GitHub reports normal operation."
        case .degraded:
            if reading.snapshot?.activeIncident?.status == "investigating" { "GitHub is investigating an incident." }
            else { reading.snapshot?.status.description ?? "GitHub reports degraded performance." }
        case .outage: "GitHub reports major disruptions."
        case .stale:
            if reading.failedAt != nil { "Couldn’t reach GitHub Status." }
            else if reading.snapshot == nil { "Getting the latest from GitHub Status." }
            else { "Waiting for a fresh update." }
        }
    }

    @ViewBuilder private var summary: some View {
        if state == .stale {
            summaryRow(
                icon: "arrow.clockwise",
                title: reading.snapshot == nil ? "GitHub Status" : "Showing last known status",
                detail: monitor.isRefreshing ? "Checking now…" : "Checks every 3 minutes",
                external: false
            )
        } else if let incident = reading.snapshot?.activeIncident {
            Link(destination: incident.url) {
                summaryRow(
                    icon: "exclamationmark",
                    title: incident.name,
                    detail: incidentDetail(incident),
                    external: true
                )
            }
            .buttonStyle(.plain)
        } else if state == .operational {
            Link(destination: StatusClient.historyURL) {
                summaryRow(icon: "checkmark", title: "No active incidents", detail: "View incident history ↗", external: false)
            }
            .buttonStyle(.plain)
        } else {
            summaryRow(
                icon: state == .outage ? "exclamationmark" : "waveform.path",
                title: reading.snapshot?.status.description ?? "GitHub service disruption",
                detail: "No incident details posted",
                external: false
            )
        }
    }

    private func incidentDetail(_ incident: GitHubIncident) -> String {
        let names = reading.snapshot?.impactedServices.prefix(2).map(\.name).joined(separator: " & ") ?? ""
        return names.isEmpty ? incident.phase : "\(names)  ·  \(incident.phase)"
    }

    private func summaryRow(icon: String, title: String, detail: String, external: Bool) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accent)
                .frame(width: 30, height: 30)
                .background(state == .operational ? Color(hex: 0x284537) : palette.orbit, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundStyle(BranchPalette.ink)
                Text(detail).font(.system(size: 11)).foregroundStyle(BranchPalette.muted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if external {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.accent)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 57)
        .branchSurface(BranchPalette.tile, border: BranchPalette.border, radius: 12)
        .accessibilityElement(children: .combine)
    }

    private var serviceSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("Watched services")
                .font(.system(size: 12.5, weight: .semibold))
                .frame(height: 20)
                .padding(.horizontal, 2)
            let services = monitor.watchedServices
            if services.isEmpty {
                Button("Choose services in Settings…", action: showSettings)
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(BranchPalette.link)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                    .branchSurface(BranchPalette.tile, border: BranchPalette.border, radius: 10)
                Spacer(minLength: 0)
            } else if services.count > 4 {
                ScrollView {
                    serviceGrid(services)
                }
                .scrollIndicators(.hidden)
            } else {
                serviceGrid(services)
                Spacer(minLength: 0)
            }
        }
        .frame(height: 125, alignment: .topLeading)
    }

    private func serviceGrid(_ services: [GitHubService]) -> some View {
        LazyVGrid(columns: [.init(.flexible(), spacing: 10), .init(.flexible())], spacing: 6) {
            ForEach(services) { service in
                serviceTile(service)
            }
        }
    }

    private func serviceTile(_ service: GitHubService) -> some View {
        let highlighted = state != .stale && service.health.rank > 0
        let tilePalette = BranchPalette(service.health == .outage ? .outage : .degraded)
        let tileBackground = highlighted ? Color(hex: service.health == .outage ? 0x3D2634 : 0x3B2E35) : BranchPalette.tile
        let label = state == .stale && reading.snapshot != nil
            ? service.health == .operational ? "Last known OK" : "Last known: \(service.health.title)"
            : service.health.title
        let dotColor = state == .stale || service.health == .unknown
            ? Color(hex: 0xAA9BBF) : highlighted ? tilePalette.accent : BranchPalette(.operational).accent
        return VStack(alignment: .leading, spacing: 2) {
            Text(service.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
            HStack(spacing: 5) {
                Circle().fill(dotColor).frame(width: 6, height: 6)
                Text(label)
                    .font(.system(size: 10))
                    .foregroundStyle(highlighted ? tilePalette.accent : BranchPalette.muted)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 46, maxHeight: 46, alignment: .leading)
        .branchSurface(tileBackground, border: highlighted ? tilePalette.border : BranchPalette.border, radius: 10)
        .accessibilityElement(children: .combine)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle().fill(BranchPalette.border).frame(height: 1)
            HStack {
                CheckedTime(reading: reading, state: state)
                    .foregroundStyle(BranchPalette.muted)
                Spacer()
                Link("GitHub Status ↗", destination: StatusClient.homepage)
                    .foregroundStyle(BranchPalette.link)
            }
            .font(.system(size: 11, weight: .medium))
            .padding(.horizontal, 2)
        }
    }
}
