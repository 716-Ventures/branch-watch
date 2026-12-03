import AppKit
import QuartzCore
import SwiftUI

@MainActor
final class MascotPlayback: ObservableObject {
    @Published var isVisible = false
}

struct AnimatedBranchMascot: NSViewRepresentable {
    let state: WatchState
    let isPlaying: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> MascotAnimationView {
        MascotAnimationView()
    }

    func updateNSView(_ view: MascotAnimationView, context: Context) {
        view.update(state: state, playsMotion: isPlaying && !reduceMotion)
    }
}

@MainActor
final class MascotAnimationView: NSView {
    private static let artworkSize = NSSize(width: 90, height: 79)
    private let face = CALayer()
    private let eyes = CALayer()
    private var state: WatchState?
    private var artworkScale: CGFloat?
    private var playsMotion = false
    private var blinkTask: Task<Void, Never>?

    init() {
        super.init(frame: NSRect(origin: .zero, size: Self.artworkSize))
        wantsLayer = true
        // Anchor the vertical compression at the center of the eyes in the artwork.
        eyes.anchorPoint = CGPoint(x: 0.5, y: 1 - 41 / Self.artworkSize.height)
        layer?.addSublayer(face)
        layer?.addSublayer(eyes)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Use init()") }

    deinit { blinkTask?.cancel() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        face.frame = bounds
        eyes.frame = bounds
        CATransaction.commit()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        refreshImageScale()
        syncBlinking()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        refreshImageScale()
    }

    func update(state: WatchState, playsMotion: Bool) {
        if self.state != state {
            self.state = state
            updateArtwork(for: state)
        }
        self.playsMotion = playsMotion
        syncBlinking()
    }

    private func refreshImageScale() {
        guard let state, let scale = window?.backingScaleFactor, scale != artworkScale else { return }
        updateArtwork(for: state)
    }

    private func updateArtwork(for state: WatchState) {
        let scale = window?.backingScaleFactor ?? 2
        let size = Self.artworkSize
        func raster(_ part: BranchMascot.Part) -> CGImage? {
            let renderer = ImageRenderer(content: BranchMascot(state: state, part: part)
                .frame(width: size.width, height: size.height))
            renderer.scale = scale
            return renderer.cgImage
        }
        guard let faceImage = raster(.faceWithoutEyes), let eyeImage = raster(.eyes) else { return }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        face.contentsScale = scale
        eyes.contentsScale = scale
        face.contents = faceImage
        eyes.contents = eyeImage
        CATransaction.commit()
        artworkScale = scale
    }

    private func syncBlinking() {
        guard playsMotion, window != nil else {
            blinkTask?.cancel()
            blinkTask = nil
            eyes.removeAnimation(forKey: "blink")
            return
        }
        guard blinkTask == nil else { return }

        blinkTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(Double.random(in: 2.7...6.7)))
                } catch {
                    return
                }
                guard !Task.isCancelled, let self else { return }
                self.blink()
            }
        }
    }

    private func blink() {
        let blink = CAKeyframeAnimation(keyPath: "transform.scale.y")
        blink.values = [1, 0.12, 0.12, 1]
        blink.keyTimes = [0, 0.36, 0.53, 1]
        blink.duration = 0.16
        eyes.add(blink, forKey: "blink")
    }
}
