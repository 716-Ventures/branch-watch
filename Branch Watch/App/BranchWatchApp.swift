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
            monitor: monitor, showSettings: { [weak self] in self?.openSettings() }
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
        let isDark = button.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let state = monitor.state
        let content = ZStack(alignment: .topLeading) {
            BranchMark(ink: isDark ? .white : Color(hex: 0x292136))
                .frame(width: 18, height: 22)
                .offset(x: 1)
            Circle()
                .fill(BranchPalette(state).accent)
                .overlay(Circle().strokeBorder(Color.black.opacity(isDark ? 0.2 : 0.45), lineWidth: 0.7))
                .frame(width: 6, height: 6)
                .offset(x: 17, y: 14)
        }
        .frame(width: 25, height: 22)
        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        guard let bitmap = renderer.cgImage else { return }
        button.image = NSImage(cgImage: bitmap, size: NSSize(width: 25, height: 22))
        let label = "Branch Watch: \(monitor.reading.headline(for: state))"
        button.setAccessibilityLabel(label)
        button.toolTip = label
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
