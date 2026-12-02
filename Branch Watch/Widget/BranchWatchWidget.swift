import SwiftUI
import WidgetKit

struct BranchEntry: TimelineEntry {
    let date: Date
    let reading: StatusReading

    var state: WatchState { reading.state(at: date, timeout: StatusClient.widgetTimeout) }

    static let preview = Self(date: .now, reading: StatusReading(
        snapshot: StatusSnapshot(
            checkedAt: .now.addingTimeInterval(-60),
            status: .init(indicator: "none", description: "All Systems Operational"),
            components: [],
            incidents: []
        ),
        failedAt: nil
    ))
}

struct BranchTimeline: TimelineProvider {
    func placeholder(in context: Context) -> BranchEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (BranchEntry) -> Void) {
        if context.isPreview {
            completion(.preview)
        } else {
            Task {
                let reading = await latestReading()
                completion(BranchEntry(date: .now, reading: reading))
            }
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BranchEntry>) -> Void) {
        Task {
            let reading = await latestReading()
            let now = Date()
            var entries = [BranchEntry(date: now, reading: reading)]
            if let snapshot = reading.snapshot, reading.failedAt == nil {
                let expiry = snapshot.checkedAt.addingTimeInterval(StatusClient.widgetTimeout)
                if expiry > now {
                    entries.append(BranchEntry(date: expiry, reading: reading))
                }
            }
            let refresh = now.addingTimeInterval(20 * 60)
            completion(Timeline(entries: entries, policy: .after(refresh)))
        }
    }

    private func latestReading() async -> StatusReading {
        let shared = StatusCache.sharedReading()
        if let shared, let timestamp = shared.failedAt ?? shared.snapshot?.checkedAt,
           Date().timeIntervalSince(timestamp) < StatusClient.pollInterval + 30 {
            return shared
        }

        let localSnapshot = StatusCache.localReading()?.snapshot
        let cachedSnapshot = [localSnapshot, shared?.snapshot].compactMap { $0 }
            .max { $0.checkedAt < $1.checkedAt }
        let reading: StatusReading
        do {
            reading = StatusReading(snapshot: try await StatusClient.fetch(), failedAt: nil)
        } catch {
            reading = StatusReading(snapshot: cachedSnapshot, failedAt: .now)
        }
        StatusCache.save(reading)
        return reading
    }
}

struct BranchWidgetView: View {
    let entry: BranchEntry

    private var palette: BranchPalette { BranchPalette(entry.state) }
    private var destination: URL {
        guard entry.state != .stale else { return StatusClient.homepage }
        return entry.reading.snapshot?.activeIncident?.url ?? StatusClient.homepage
    }

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width, geometry.size.height) / 166
            ZStack(alignment: .topLeading) {
                HStack(spacing: 6) {
                    BranchMark(ink: palette.accent)
                        .frame(width: 18, height: 22)
                    Text("GitHub")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.secondary)
                }
                .offset(x: 13, y: 13)

                BranchMascot(state: entry.state)
                    .frame(width: 90, height: 79)
                    .offset(x: 73, y: 28)

                VStack(alignment: .leading, spacing: 7) {
                    Text(entry.reading.headline(for: entry.state, compact: true))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(BranchPalette.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                        .frame(height: 27, alignment: .bottomLeading)
                    CheckedTime(reading: entry.reading, state: entry.state)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.secondary)
                        .minimumScaleFactor(0.8)
                }
                .frame(width: 140, alignment: .leading)
                .offset(x: 13, y: 104)
            }
            .frame(width: 166, height: 166, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .containerBackground(for: .widget) {
            palette.background.overlay {
                RoundedRectangle(cornerRadius: 22).strokeBorder(palette.border, lineWidth: 1)
            }
        }
        .widgetURL(destination)
        .accessibilityElement(children: .combine)
    }
}

@main
struct BranchWatchWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: StatusClient.widgetKind, provider: BranchTimeline()) { entry in
            BranchWidgetView(entry: entry)
        }
        .configurationDisplayName("Branch Watch")
        .description("GitHub status and active disruptions at a glance.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}
