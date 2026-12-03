import SwiftUI

struct WideWidgetView: View {
    let entry: BranchEntry

    private var status: WidgetStatus { entry.status }
    private var palette: BranchPalette { BranchPalette(status.state) }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 350, geometry.size.height / 166)
            layout
                .scaleEffect(scale)
                .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
        }
    }

    private var layout: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 6) {
                BranchMark(ink: palette.accent).frame(width: 18, height: 22)
                Text("GitHub")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.secondary)
            }
            .offset(x: 13, y: 12)

            BranchMascot(state: status.state)
                .frame(width: 64, height: 56)
                .offset(x: 135, y: 10)

            Text(status.headline)
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(BranchPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .frame(width: 183, height: 27, alignment: .leading)
                .offset(x: 16, y: 67)

            Text(status.detail)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.secondary)
                .lineLimit(2)
                .frame(width: 181, height: 31, alignment: .topLeading)
                .offset(x: 17, y: 99)

            CheckedTime(reading: entry.reading, state: status.state)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.secondary)
                .minimumScaleFactor(0.8)
                .frame(width: 181, height: 15, alignment: .leading)
                .offset(x: 17, y: 137)

            servicesPanel.offset(x: 208, y: 12)
        }
        .frame(width: 350, height: 166, alignment: .topLeading)
    }

    private var servicesPanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(status.showsLastKnownStatus ? "Last known status" : "Watched services")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(BranchPalette.ink)
                .padding(.bottom, 8)
            if status.services.isEmpty {
                Text("No watched services")
                    .font(.system(size: 10))
                    .foregroundStyle(palette.secondary)
                    .padding(.top, 4)
            }
            ForEach(Array(status.services.enumerated()), id: \.element.id) { index, service in
                if index > 0 {
                    Rectangle().fill(panelBorder).frame(height: 1)
                }
                serviceRow(service).frame(height: 24)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: 130, height: 142, alignment: .topLeading)
        .branchSurface(panelBackground, border: panelBorder, radius: 14)
    }

    private func serviceRow(_ service: GitHubService) -> some View {
        let color = serviceColor(service.health)
        return HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
                .accessibilityHidden(true)
            Text(service.name)
                .font(.system(size: 10.3, weight: .medium))
                .foregroundStyle(BranchPalette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            Spacer(minLength: 1)
            Text(shortLabel(service.health))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(color)
                .fixedSize(horizontal: true, vertical: false)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(service.name), \(service.health.title)")
    }

    private func shortLabel(_ health: ServiceHealth) -> String {
        switch health {
        case .operational: "OK"
        case .degraded: "Slow"
        case .partial: "Partial"
        case .outage: "Down"
        case .maintenance: "Maint."
        case .unknown: "Unknown"
        }
    }

    private func serviceColor(_ health: ServiceHealth) -> Color {
        if status.state == .stale { return palette.accent }
        switch health {
        case .operational: return BranchPalette(.operational).accent
        case .outage: return BranchPalette(.outage).accent
        case .degraded, .partial, .maintenance: return BranchPalette(.degraded).accent
        case .unknown: return BranchPalette.muted
        }
    }

    private var panelBackground: Color {
        switch status.state {
        case .operational: Color(hex: 0x102B33)
        case .degraded: Color(hex: 0x322532)
        case .outage: Color(hex: 0x352030)
        case .stale: Color(hex: 0x2C243C)
        }
    }

    private var panelBorder: Color {
        switch status.state {
        case .operational: Color(hex: 0x254951)
        case .degraded: Color(hex: 0x513A43)
        case .outage: Color(hex: 0x523349)
        case .stale: Color(hex: 0x453957)
        }
    }
}
