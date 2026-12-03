import AppKit
import Combine
import OSLog
import Sparkle

@MainActor
final class AppUpdates: NSObject, ObservableObject, SPUUpdaterDelegate {
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false

    private lazy var updater = SPUUpdater(
        hostBundle: .main,
        applicationBundle: .main,
        userDriver: ReleasePageDriver(hostBundle: .main, delegate: nil),
        delegate: self
    )

    func start() {
        updater.publisher(for: \.automaticallyChecksForUpdates).assign(to: &$automaticallyChecksForUpdates)
        do {
            try updater.start()
            updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheckForUpdates)
        } catch {
            Logger(subsystem: "com.chrisjdavis.branchwatch", category: "updates")
                .error("Could not start Sparkle: \(error.localizedDescription, privacy: .public)")
        }
    }

    func checkForUpdates() {
        updater.checkForUpdates()
    }

    func setAutomaticChecks(_ enabled: Bool) {
        updater.automaticallyChecksForUpdates = enabled
    }

    func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        Bundle.main.object(forInfoDictionaryKey: "BranchWatchUpdateChannel") as? String == "preview"
            ? ["preview"] : []
    }

    func updater(_ updater: SPUUpdater, shouldDownloadReleaseNotesForUpdate updateItem: SUAppcastItem) -> Bool {
        false
    }
}

@MainActor
private final class ReleasePageDriver: SPUStandardUserDriver {
    private static let releasesURL = URL(string: "https://github.com/716-Ventures/branch-watch/releases")!

    override func showUpdateFound(
        with appcastItem: SUAppcastItem,
        state: SPUUserUpdateState,
        reply: @escaping (SPUUserUpdateChoice) -> Void
    ) {
        dismissUpdateInstallation()

        let alert = NSAlert()
        alert.messageText = "A Branch Watch update is available"
        alert.informativeText = "Version \(appcastItem.displayVersionString) (build \(appcastItem.versionString)) is available on GitHub."
        alert.addButton(withTitle: "Open GitHub Releases")
        alert.addButton(withTitle: "Later").keyEquivalent = "\u{1b}"

        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(Self.releasesURL)
        }
        reply(.dismiss)
    }
}
