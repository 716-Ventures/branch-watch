import AppKit

@MainActor
final class MenuPanel: NSPanel {
    static let width: CGFloat = 368
    static let serviceTileHeight: CGFloat = 46
    static let serviceRowSpacing: CGFloat = 6
    static let serviceColumns = 2
    private static let heightWithoutServiceRows: CGFloat = 340
    var onDismiss: (() -> Void)?

    private weak var anchor: NSStatusBarButton?
    private var outsideClickMonitors: [Any] = []

    init() {
        super.init(contentRect: NSRect(origin: .zero, size: NSSize(width: Self.width, height: Self.preferredHeight(forServiceCount: 4))),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        hidesOnDeactivate = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        appearance = NSAppearance(named: .darkAqua)
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    func show(below button: NSStatusBarButton, serviceCount: Int) {
        guard !isVisible, let frame = panelFrame(below: button, serviceCount: serviceCount) else { return }
        anchor = button
        setFrame(frame, display: true)
        makeKeyAndOrderFront(nil)
        if isVisible { watchOutsideClicks() }
    }

    func resize(forServiceCount count: Int) {
        guard isVisible, let anchor, let frame = panelFrame(below: anchor, serviceCount: count),
              frame != self.frame else { return }
        setFrame(frame, display: true)
    }

    private func panelFrame(below button: NSStatusBarButton, serviceCount: Int) -> CGRect? {
        guard let window = button.window else { return nil }
        let item = window.convertToScreen(button.convert(button.bounds, to: nil))
        let center = CGPoint(x: item.midX, y: item.midY)
        let screen = NSScreen.screens.first { $0.frame.contains(center) } ?? window.screen ?? NSScreen.main
        return screen.map { Self.placement(below: item, inside: $0.visibleFrame, serviceCount: serviceCount) }
    }

    func dismiss() {
        if isVisible { orderOut(nil) }
    }

    override func orderOut(_ sender: Any?) {
        let wasVisible = isVisible
        outsideClickMonitors.forEach(NSEvent.removeMonitor)
        outsideClickMonitors.removeAll()
        anchor = nil
        super.orderOut(sender)
        if wasVisible { onDismiss?() }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    static func preferredHeight(forServiceCount count: Int) -> CGFloat {
        let rows = max(1, (count + serviceColumns - 1) / serviceColumns)
        return heightWithoutServiceRows + CGFloat(rows) * serviceTileHeight
            + CGFloat(rows - 1) * serviceRowSpacing
    }

    static func placement(below item: CGRect, inside visibleFrame: CGRect, serviceCount: Int) -> CGRect {
        let gap: CGFloat = 4
        let minX = visibleFrame.minX + gap
        let maxX = max(minX, visibleFrame.maxX - gap - width)
        let x = min(max(item.midX - width / 2, minX), maxX)
        let top = max(visibleFrame.minY + 1, min(item.minY, visibleFrame.maxY) - gap)
        let height = min(preferredHeight(forServiceCount: serviceCount), top - visibleFrame.minY)
        return CGRect(x: x, y: top - height, width: width, height: height)
    }

    private func watchOutsideClicks() {
        let events: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        if let monitor = NSEvent.addLocalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handleClick(event)
            return event
        }) {
            outsideClickMonitors.append(monitor)
        }
        if let monitor = NSEvent.addGlobalMonitorForEvents(matching: events, handler: { [weak self] event in
            self?.handleClick(event)
        }) {
            outsideClickMonitors.append(monitor)
        }
    }

    private func handleClick(_ event: NSEvent) {
        let point = event.window?.convertPoint(toScreen: event.locationInWindow) ?? event.locationInWindow
        guard !frame.contains(point) else { return }
        if let anchor, let window = anchor.window {
            let item = window.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            // A status-item click can arrive through the global monitor before its action.
            let top = window.screen?.frame.maxY ?? window.frame.maxY
            if point.x >= item.minX, point.x < item.maxX, point.y >= item.minY, point.y <= max(top, item.maxY) {
                return
            }
        }
        dismiss()
    }
}
