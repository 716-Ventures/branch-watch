import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 255) / 255,
            green: Double((hex >> 8) & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }
}

struct BranchPalette {
    let accent: Color
    let orbit: Color
    let background: Color
    let border: Color
    let secondary: Color

    init(_ state: WatchState) {
        let values: (UInt32, UInt32, UInt32, UInt32, UInt32)
        switch state {
        case .operational: values = (0xBDFB9B, 0x16514D, 0x0D363B, 0x387369, 0xCBE8DC)
        case .degraded: values = (0xFFD173, 0x594332, 0x402E38, 0x866444, 0xF7E1B5)
        case .outage: values = (0xFFABA7, 0x5C354C, 0x422638, 0x93536A, 0xF8D0DF)
        case .stale: values = (0xC6B7F2, 0x4B3B65, 0x352C49, 0x66547E, 0xE4D9FF)
        }
        accent = Color(hex: values.0)
        orbit = Color(hex: values.1)
        background = Color(hex: values.2)
        border = Color(hex: values.3)
        secondary = Color(hex: values.4)
    }

    static let ink = Color(hex: 0xF7F2FF)
    static let muted = Color(hex: 0xC4B5D9)
    static let link = Color(hex: 0xD6BDF3)
    static let tile = Color(hex: 0x261E34)
    static let border = Color(hex: 0x40344F)
    static let control = Color(hex: 0x302641)
}

struct BranchMark: View {
    var ink: Color

    var body: some View {
        Canvas { context, size in
            let sx = size.width / 18
            let sy = size.height / 22
            var path = Path()
            path.move(to: CGPoint(x: 5, y: 7))
            path.addLine(to: CGPoint(x: 5, y: 16))
            path.move(to: CGPoint(x: 5, y: 11))
            path.addLines([CGPoint(x: 10, y: 11), CGPoint(x: 13, y: 8), CGPoint(x: 13, y: 7)])
            let transform = CGAffineTransform(scaleX: sx, y: sy)
            context.stroke(path.applying(transform), with: .color(ink), style: StrokeStyle(lineWidth: 1.7 * sx, lineCap: .round, lineJoin: .round))
            for (x, y) in [(2.5, 2.0), (10.5, 2.0), (2.5, 15.5)] {
                let node = Path(ellipseIn: CGRect(x: x, y: y, width: 5, height: 5))
                context.stroke(node.applying(transform), with: .color(ink), lineWidth: 1.65 * sx)
            }
        }
        .accessibilityHidden(true)
    }
}

struct BranchMascot: View {
    enum Part {
        case complete, faceWithoutEyes, eyes
    }

    let state: WatchState
    var part: Part = .complete
    var usesMenuBarTile = false

    var body: some View {
        let palette = BranchPalette(state)
        Canvas { context, size in
            let artwork = usesMenuBarTile ? CGRect(x: 2.5, y: -3.5, width: 78, height: 78)
                : CGRect(x: 0, y: 0, width: 90, height: 79)
            let sx = size.width / artwork.width
            let sy = size.height / artwork.height
            let transform = CGAffineTransform(a: sx, b: 0, c: 0, d: sy,
                                              tx: -artwork.minX * sx, ty: -artwork.minY * sy)
            func block(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ color: Color) {
                let path = Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r)
                context.fill(path.applying(transform), with: .color(color))
            }
            func dot(_ x: Double, _ y: Double, _ diameter: Double, _ color: Color) {
                let path = Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter))
                context.fill(path.applying(transform), with: .color(color))
            }
            func glyph(_ letter: String, x: Double, y: Double, pointSize: Double) {
                let text = Text(letter).font(.system(size: pointSize * sy, weight: .heavy))
                    .foregroundStyle(palette.accent)
                context.draw(text, at: CGPoint(x: x, y: y).applying(transform), anchor: .topLeading)
            }

            func drawEyes() {
                let height = state == .stale ? 2.0 : 6.0
                block(30, 38, 4, height, 2, palette.accent)
                block(51, 38, 4, height, 2, palette.accent)
            }

            if part == .eyes {
                drawEyes()
                return
            }

            if usesMenuBarTile {
                block(artwork.minX, artwork.minY, artwork.width, artwork.height, 12.5, palette.orbit)
            } else {
                dot(4, 0, 78, palette.orbit)
            }
            block(40, 11, 3, 15, 1.5, palette.accent)
            block(42, 15, 14, 3, 1.5, palette.accent)
            block(53, 8, 3, 10, 1.5, palette.accent)
            dot(38, 7, 7, palette.accent)
            dot(51, 4, 7, palette.accent)
            block(27, 57, 7, 10, 3, palette.accent)
            block(50, 57, 7, 10, 3, palette.accent)
            block(16, 23, 53, 39, 15, palette.accent)
            block(22, 30, 41, 23, 9, Color(hex: 0x231F30))
            if part == .complete { drawEyes() }

            switch state {
            case .operational:
                var smile = Path()
                smile.move(to: CGPoint(x: 38.26, y: 43.35))
                smile.addCurve(to: CGPoint(x: 42.55, y: 46.02),
                               control1: CGPoint(x: 39.23, y: 45.10), control2: CGPoint(x: 40.70, y: 46.02))
                smile.addCurve(to: CGPoint(x: 46.83, y: 43.35),
                               control1: CGPoint(x: 44.39, y: 46.02), control2: CGPoint(x: 45.86, y: 45.10))
                context.stroke(smile.applying(transform), with: .color(palette.accent),
                               style: StrokeStyle(lineWidth: 1.15 * sx, lineCap: .round))
                dot(69, 18, 5, palette.accent)
                dot(9, 55, 3, palette.accent)
            case .degraded:
                var mouth = Path()
                mouth.move(to: CGPoint(x: 36.5, y: 46))
                mouth.addCurve(to: CGPoint(x: 43, y: 46),
                               control1: CGPoint(x: 38.7, y: 42.5), control2: CGPoint(x: 40.8, y: 42.5))
                mouth.addCurve(to: CGPoint(x: 49.5, y: 46),
                               control1: CGPoint(x: 45.2, y: 49.5), control2: CGPoint(x: 47.3, y: 49.5))
                context.stroke(mouth.applying(transform), with: .color(palette.accent),
                               style: StrokeStyle(lineWidth: 1.9 * sx, lineCap: .round))
                glyph("!", x: 70, y: 9, pointSize: 17)
            case .outage:
                dot(40, 43, 6, palette.accent)
                glyph("!", x: 70, y: 9, pointSize: 17)
            case .stale:
                glyph("z", x: usesMenuBarTile ? 60 : 71, y: usesMenuBarTile ? 9.5 : 8, pointSize: 13)
                glyph("z", x: usesMenuBarTile ? 69 : 80, y: usesMenuBarTile ? 3 : 0, pointSize: 10)
            }
        }
        .accessibilityHidden(true)
    }
}

struct CheckedTime: View {
    let reading: StatusReading
    let state: WatchState

    var body: some View {
        if let date = reading.snapshot?.checkedAt {
            let prefix = state == .stale ? "Last checked " : "Checked "
            Text("\(prefix)\(date, style: .relative) ago")
                .lineLimit(1)
        } else {
            Text(reading.failedAt == nil ? "Waiting for first check" : "No successful check yet")
                .lineLimit(1)
        }
    }
}

extension View {
    func branchSurface(_ color: Color, border: Color, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(color, in: shape).overlay {
            shape.strokeBorder(border, lineWidth: 1).allowsHitTesting(false)
        }
    }
}
