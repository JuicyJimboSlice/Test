import SwiftUI
import UIKit

enum Theme {
    private static func color(_ light: UInt32, _ dark: UInt32) -> Color {
        func ui(_ h: UInt32) -> UIColor {
            UIColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: 1)
        }
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
    }
    static let sky = color(0x0872b5, 0x0b4a73)
    static let deep = color(0x05568c, 0x07324f)
    static let target = color(0xff5a36, 0xff5a36)
    static let action = color(0x05568c, 0x7cc8f2)
    static let sun = color(0xffd84a, 0xffd84a)
    static let warning = color(0xb32a0a, 0xff9a80)
    static let figure = Font.system(size: 34, weight: .bold).width(.condensed)
}

/// Places chart labels so they don't overlap each other or run off the edge.
struct LabelPlacer {
    var taken: [CGRect] = []

    /// Keeps labels off a dot.
    mutating func reserve(_ p: CGPoint, _ r: CGFloat) { taken.append(CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)) }

    mutating func draw(_ name: String, at p: CGPoint, gap: CGFloat, in ctx: GraphicsContext, size: CGSize, shade: Color, always: Bool = false) {
        let text = ctx.resolve(Text(name).font(.system(size: 14, weight: .semibold)).foregroundColor(.white))
        let m = text.measure(in: size), w = m.width, h = m.height
        let spots = [CGPoint(x: p.x - w / 2, y: p.y - gap - h), CGPoint(x: p.x - w / 2, y: p.y + gap),
                     CGPoint(x: p.x + gap + 4, y: p.y - h / 2), CGPoint(x: p.x - gap - 4 - w, y: p.y - h / 2)]
        var fallback: CGPoint?
        for s in spots {
            let box = CGRect(x: s.x - 3, y: s.y, width: w + 6, height: h)
            if box.minX < 2 || box.maxX > size.width - 2 || box.minY < 0 || box.maxY > size.height { continue }
            if taken.contains(where: { $0.intersects(box) }) { fallback = fallback ?? s; continue }
            paint(s)
            return
        }
        if always, let s = fallback { paint(s) }

        func paint(_ s: CGPoint) {
            let box = CGRect(x: s.x - 3, y: s.y, width: w + 6, height: h)
            taken.append(box)
            ctx.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(shade.opacity(0.75)))
            ctx.draw(text, in: CGRect(x: s.x, y: s.y, width: w, height: h))
        }
    }
}

func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }

enum Guide {
    static func text(_ s: Satellite, pointing p: Look?, target t: Look) -> String {
        if t.el <= 0 { return s.isFixed ? "Below your horizon, so it can't be received here." : "Below the horizon right now. See Passes for the next one." }
        guard let p else { return "" }
        if Geo.separation(p, t) < 2 { return "On target" }
        let a = Geo.diff(t.az - p.az), e = t.el - p.el
        var parts: [String] = []
        if abs(a) > 1 { parts.append("\(a > 0 ? "turn right" : "turn left") \(Int(abs(a).rounded()))°") }
        if abs(e) > 1 { parts.append("\(e > 0 ? "tilt up" : "tilt down") \(Int(abs(e).rounded()))°") }
        let s = parts.joined(separator: ", ")
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
