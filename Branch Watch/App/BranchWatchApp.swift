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
    private let statusItem = NSStatusBar.system.statusItem(withLength: 32)
    private let popover = NSPopover()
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
        guard let button = statusItem.button else { return }
        button.target = self
        button.action = #selector(togglePanel)
        appearanceObserver = button.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in self?.updateStatusIcon() }
        }
        popover.behavior = .transient
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.contentSize = NSSize(width: 368, height: 438)
        popover.contentViewController = NSHostingController(rootView: StatusPanel(
            monitor: monitor,
            showSettings: { [weak self] in self?.openSettings() },
            closePanel: { [weak self] in self?.popover.performClose(nil) }
        ))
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

        let icon = BranchMascot(state: state)
            .frame(width: 25, height: 22)
        let renderer = ImageRenderer(content: icon)
        renderer.scale = scale
        guard let bitmap = renderer.cgImage else { return }
        button.image = NSImage(cgImage: bitmap, size: NSSize(width: 25, height: 22))
        renderedIcon = style
    }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem.button else { return }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    private func openSettings() {
        popover.performClose(nil)
        let window: NSWindow
        if let settingsWindow {
            window = settingsWindow
        } else {
            window = NSWindow(contentViewController: NSHostingController(rootView: PreferencesView(monitor: monitor)))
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
