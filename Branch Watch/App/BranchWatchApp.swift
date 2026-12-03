import AppKit
import SwiftUI

@main
struct BranchWatchApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        Settings { EmptyView() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let monitor = Monitor()
    private let updates = AppUpdates()
    private let playback = MascotPlayback()
    private let statusItem = NSStatusBar.system.statusItem(withLength: 32)
    private let menuPanel = MenuPanel()
    private var settingsWindow: NSWindow?
    private var appearanceObserver: NSKeyValueObservation?
    private var stateTask: Task<Void, Never>?
    private var renderedIcon: IconStyle?

    private struct IconStyle: Equatable {
        let state: WatchState
        let scale: CGFloat
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        updates.start()
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(togglePanel)
        appearanceObserver = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateStatusIcon() }
        }
        menuPanel.onDismiss = { [weak self] in self?.playback.isVisible = false }
        let panelController = NSHostingController(rootView: StatusPanel(
            monitor: monitor,
            playback: playback,
            updates: updates,
            showSettings: { [weak self] in self?.openSettings() },
            checkForUpdates: { [weak self] in self?.checkForUpdates() },
            closePanel: { [weak self] in self?.menuPanel.dismiss() },
            resizePanel: { [weak self] count in self?.menuPanel.resize(forServiceCount: count) }
        ))
        panelController.sizingOptions = []
        menuPanel.contentViewController = panelController
        updateStatusIcon()
        stateTask = Task { [weak self, monitor] in
            for await _ in monitor.$reading.values {
                self?.updateStatusIcon()
            }
        }
        monitor.start()
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        let state = monitor.state
        let label = "Branch Watch: \(monitor.reading.headline(for: state))"
        button.setAccessibilityLabel(label)
        button.toolTip = label

        let scale = button.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2
        let style = IconStyle(state: state, scale: scale)
        guard renderedIcon != style else { return }

        let iconSize: CGFloat = 22
        let icon = BranchMascot(state: state, usesMenuBarTile: true)
            .frame(width: iconSize, height: iconSize)
        let renderer = ImageRenderer(content: icon)
        renderer.scale = scale
        guard let bitmap = renderer.cgImage else { return }
        button.image = NSImage(cgImage: bitmap, size: NSSize(width: iconSize, height: iconSize))
        renderedIcon = style
    }

    @objc private func togglePanel() {
        if menuPanel.isVisible {
            menuPanel.dismiss()
            return
        }
        guard let button = statusItem.button else { return }
        menuPanel.show(below: button, serviceCount: monitor.watchedServices.count)
        playback.isVisible = menuPanel.isVisible
    }

    private func checkForUpdates() {
        menuPanel.dismiss()
        NSApp.activate()
        updates.checkForUpdates()
    }

    private func openSettings() {
        menuPanel.dismiss()
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentViewController: NSHostingController(
                rootView: PreferencesView(monitor: monitor, updates: updates)
            ))
            window.title = "Branch Watch Settings"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        Task { await monitor.loadPreferences() }
    }
}
