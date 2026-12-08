import SwiftUI

/// The whole sky seen from above: the rim is the horizon, the middle is straight up.
struct SkyDisc: View {
    let satellites: [Satellite]
    let selected: Satellite
    let observer: Observer
    let now: Date
    let pointing: Look?
    let heading: Double
    let onPick: (Satellite) -> Void

    private func radius(_ size: CGSize) -> CGFloat { min(size.width, size.height) / 2 - 24 }

    private func place(_ l: Look, _ size: CGSize) -> CGPoint {
        let r = radius(size) * CGFloat((90 - l.el) / 90), a = (l.az - heading) * Geo.rad
        return CGPoint(x: size.width / 2 + r * CGFloat(sin(a)), y: size.height / 2 - r * CGFloat(cos(a)))
    }

    private func path(_ looks: [Look], _ size: CGSize) -> Path {
        var p = Path(), drawing = false
        for l in looks {
            if l.el <= 0 { drawing = false; continue }
            if drawing { p.addLine(to: place(l, size)) } else { p.move(to: place(l, size)) }
            drawing = true
        }
        return p
    }

    var body: some View {
        GeometryReader { geo in
            Canvas { ctx, size in draw(ctx, size) }
                .contentShape(Rectangle())
                .onTapGesture { tap in
                    let hits = satellites.map { ($0, $0.look(from: observer, now)) }.filter { $0.1.el > 0 }
                        .map { s, l -> (Satellite, CGFloat) in
                            let p = place(l, geo.size)
                            return (s, hypot(p.x - tap.x, p.y - tap.y))
                        }
                    if let best = hits.min(by: { $0.1 < $1.1 }), best.1 < 24 { onPick(best.0) }
                }
        }
        .accessibilityElement()
        .accessibilityLabel("Sky chart")
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize) {
        let c = CGPoint(x: size.width / 2, y: size.height / 2), r = radius(size), white = Color.white
        ctx.fill(circle(c, r), with: .radialGradient(Gradient(colors: [Theme.deep, Theme.sky]), center: c, startRadius: 0, endRadius: r))
        for e in [30.0, 60.0] { ctx.stroke(circle(c, r * CGFloat((90 - e) / 90)), with: .color(white.opacity(0.32)), lineWidth: 1) }

        for a in stride(from: 0, to: 360, by: 10) {
            let k = (Double(a) - heading) * Geo.rad, major = a % 30 == 0
            if a % 90 == 0 {
                let p = CGPoint(x: c.x + (r + 13) * CGFloat(sin(k)), y: c.y - (r + 13) * CGFloat(cos(k)))
                ctx.draw(Text(["N", "E", "S", "W"][a / 90]).font(.system(size: 17, weight: .bold)), at: p, anchor: .center)
                continue
            }
            var tick = Path()
            for (i, d) in [r + 2, r + (major ? 11 : 7)].enumerated() {
                let p = CGPoint(x: c.x + d * CGFloat(sin(k)), y: c.y - d * CGFloat(cos(k)))
                if i == 0 { tick.move(to: p) } else { tick.addLine(to: p) }
            }
            ctx.stroke(tick, with: .color(.primary), lineWidth: major ? 2 : 1)
        }

        let arc = stride(from: -90.0, through: 90, by: 1.5).map { Geo.look(from: observer, to: Geo.stationary(lon: observer.lon + $0)) }
        ctx.stroke(path(arc, size), with: .color(white.opacity(0.75)), lineWidth: 2)

        let t = selected.look(from: observer, now)
        if t.el > 0 {
            var line = Path()
            line.move(to: c)
            line.addLine(to: place(Look(az: t.az, el: 0), size))
            ctx.stroke(line, with: .color(Theme.target), lineWidth: 3)
        }
        if !selected.isFixed {
            let track = stride(from: -12.0, through: 12, by: 0.5).map { selected.look(from: observer, now.addingTimeInterval($0 * 60)) }
            ctx.stroke(path(track, size), with: .color(white), style: StrokeStyle(lineWidth: 2, dash: [4, 5]))
        }

        var moving: [(String, CGPoint)] = [], labels = LabelLayout()
        for s in satellites where s.id != selected.id {
            let l = s.look(from: observer, now)
            if l.el <= 0 { continue }
            let p = place(l, size)
            ctx.fill(circle(p, s.isFixed ? 3.2 : 5), with: .color(white))
            labels.reserve(p, s.isFixed ? 3 : 5)
            if !s.isFixed { moving.append((s.name, p)) }
        }
        let sun = Geo.look(from: observer, to: Geo.sun(now))
        if sun.el > 0 { labels.reserve(place(sun, size), 8) }
        if t.el > 0 {
            let p = place(t, size)
            ctx.fill(circle(p, 9), with: .color(Theme.target))
            ctx.stroke(circle(p, 9), with: .color(white), lineWidth: 3)
            labels.draw(selected.name, at: p, gap: 13, in: ctx, size: size, shade: Theme.deep, reach: 4, always: true)
            labels.taken.append(CGRect(x: p.x - 10, y: p.y - 10, width: 20, height: 20))
        }
        if sun.el > 0 {
            ctx.fill(circle(place(sun, size), 8), with: .color(Theme.sun))
            labels.draw("Sun", at: place(sun, size), gap: 11, in: ctx, size: size, shade: Theme.deep, reach: 4)
        }
        for (n, p) in moving { labels.draw(n, at: p, gap: 8, in: ctx, size: size, shade: Theme.deep, reach: 4, always: true) }
        if let q = pointing { ctx.stroke(circle(place(Look(az: q.az, el: max(0, q.el)), size), 14), with: .color(white), lineWidth: 3) }
    }
}
