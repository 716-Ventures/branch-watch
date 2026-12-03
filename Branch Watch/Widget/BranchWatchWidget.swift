import SwiftUI
import WidgetKit

struct BranchEntry: TimelineEntry {
    let date: Date
    let reading: StatusReading

    let status: WidgetStatus

    init(date: Date, reading: StatusReading, watchedIDs: Set<String>) {
        self.date = date
        self.reading = reading
        status = WidgetStatus(reading: reading, at: date, watching: watchedIDs)
    }

    static let preview = Self(date: .now, reading: StatusReading(
        snapshot: StatusSnapshot(
            checkedAt: .now.addingTimeInterval(-60),
            status: .init(indicator: "none", description: "All Systems Operational"),
            components: GitHubService.defaults.map { .init(id: $0.id, name: $0.name, health: .operational) },
            incidents: []
        ),
        failedAt: nil
    ), watchedIDs: Set(GitHubService.defaultIDs))
}

struct BranchTimeline: TimelineProvider {
    private var watchedIDs: Set<String> { StatusCache.sharedWatchedIDs() ?? Set(GitHubService.defaultIDs) }

    func placeholder(in context: Context) -> BranchEntry { .preview }

    func getSnapshot(in context: Context, completion: @escaping (BranchEntry) -> Void) {
        if context.isPreview {
            completion(.preview)
            return
        }
        let reading = newestReading(StatusCache.sharedReading(), StatusCache.localReading()) ?? .initial
        completion(BranchEntry(date: .now, reading: reading, watchedIDs: watchedIDs))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<BranchEntry>) -> Void) {
        Task {
            let reading = await latestReading()
            let now = Date()
            let watchedIDs = watchedIDs
            var entries = [BranchEntry(date: now, reading: reading, watchedIDs: watchedIDs)]
            if let snapshot = reading.snapshot, reading.failedAt == nil {
                let expiry = snapshot.checkedAt.addingTimeInterval(StatusClient.widgetTimeout)
                if expiry > now {
                    entries.append(BranchEntry(date: expiry, reading: reading, watchedIDs: watchedIDs))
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
        let reading = await StatusClient.refresh(lastKnown: cachedSnapshot)
        StatusCache.save(reading)
        return reading
    }

    private func newestReading(_ shared: StatusReading?, _ local: StatusReading?) -> StatusReading? {
        [shared, local].compactMap { $0 }.max {
            ($0.failedAt ?? $0.snapshot?.checkedAt ?? .distantPast)
                < ($1.failedAt ?? $1.snapshot?.checkedAt ?? .distantPast)
        }
    }
}

struct BranchWidgetView: View {
    let entry: BranchEntry

    @Environment(\.widgetFamily) private var family
    private var palette: BranchPalette { BranchPalette(entry.status.state) }

    var body: some View {
        Group {
            if family == .systemMedium {
                WideWidgetView(entry: entry)
            } else {
                smallWidget
            }
        }
        .containerBackground(for: .widget) {
            palette.background
        }
        .widgetURL(entry.status.destination)
        .accessibilityElement(children: .combine)
    }

    private var smallWidget: some View {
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

                WidgetMascot(state: entry.status.state)
                    .frame(width: 90, height: 79)
                    .offset(x: 73, y: 28)

                VStack(alignment: .leading, spacing: 7) {
                    Text(entry.status.compactHeadline)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(BranchPalette.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.78)
                        .frame(height: 27, alignment: .bottomLeading)
                    CheckedTime(reading: entry.reading, state: entry.status.state)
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

    }
}

struct WidgetMascot: View {
    let state: WatchState

    var body: some View {
        BranchMascot(state: state)
            .transaction {
                $0.animation = nil
                $0.disablesAnimations = true
            }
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
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}
