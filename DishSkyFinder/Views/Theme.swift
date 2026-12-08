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

extension LabelLayout {
    mutating func draw(_ name: String, at p: CGPoint, gap: CGFloat, in ctx: GraphicsContext, size: CGSize, shade: Color, reach: Int = 1, always: Bool = false) {
        let text = ctx.resolve(Text(name).font(.system(size: 14, weight: .semibold)).foregroundColor(.white))
        let m = text.measure(in: size)
        guard let box = place(width: m.width + 6, height: m.height, at: p, gap: gap, in: size, reach: reach, always: always) else { return }
        // A short line ties the name to its dot when it had to move away.
        let near = CGPoint(x: min(max(p.x, box.minX), box.maxX), y: min(max(p.y, box.minY), box.maxY))
        if hypot(near.x - p.x, near.y - p.y) > gap + 4 {
            var line = Path()
            line.move(to: p)
            line.addLine(to: near)
            ctx.stroke(line, with: .color(.white.opacity(0.8)), lineWidth: 1)
        }
        ctx.fill(Path(roundedRect: box, cornerRadius: 4), with: .color(shade.opacity(0.75)))
        ctx.draw(text, in: CGRect(x: box.minX + 3, y: box.minY, width: m.width, height: m.height))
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
