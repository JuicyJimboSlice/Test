import SwiftUI

struct WorldMapView: View {
    @EnvironmentObject var model: AppModel

    /// Coastlines as fractions of the map's width and height.
    private static let land: Path = {
        guard let u = Bundle.main.url(forResource: "land", withExtension: "json"), let d = try? Data(contentsOf: u),
              let rings = try? JSONDecoder().decode([[[Double]]].self, from: d) else { return Path() }
        var p = Path()
        for r in rings {
            for (i, c) in r.enumerated() where c.count == 2 {
                let q = CGPoint(x: (c[0] + 180) / 360, y: (90 - c[1]) / 180)
                if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
            }
            p.closeSubpath()
        }
        return p
    }()

    private func sub(_ s: Satellite, _ t: Date) -> SubPoint? {
        if let o = s.orbit { return o.position(t).map { Geo.subPoint($0) } }
        return s.lon.map { SubPoint(lat: 0, lon: $0, alt: 35786) }
    }
    private func spot(_ lat: Double, _ lon: Double, _ z: CGSize) -> CGPoint {
        CGPoint(x: CGFloat((Geo.diff(lon) + 180) / 360) * z.width, y: CGFloat((90 - lat) / 180) * z.height)
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { time in
                let s = model.selected, p = sub(s, time.date)
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        GeometryReader { g in
                            Canvas { ctx, size in draw(ctx, size, time.date) }
                                .contentShape(Rectangle())
                                .onTapGesture { tap in pick(tap, g.size, time.date) }
                        }
                        .aspectRatio(2, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .accessibilityElement().accessibilityLabel("World map with satellite positions")
                        Text("Tap a satellite to select it. The line is its ground track. The ring is the area that can see it.").font(.footnote).foregroundStyle(.secondary)
                        if let p {
                            let a = model.distance(p.alt)
                            LabeledContent("Directly above", value: String(format: "%.1f°%@, %.1f°%@", abs(p.lat), p.lat < 0 ? "S" : "N", abs(p.lon), p.lon < 0 ? "W" : "E"))
                            LabeledContent("Altitude", value: a.value + " " + a.unit)
                            LabeledContent("Orbit", value: s.isFixed ? (s.drift > 1 ? "24 hours, figure-eight" : "Fixed over one spot") : "\(Int((s.orbit?.periodMinutes ?? 0).rounded())) min")
                        } else { Text("No position. This orbit data is too old.") }
                    }
                    .padding()
                }
            }
            .navigationTitle(model.selected.name)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { Diagnostics.note("shown map") }
    }

    private func pick(_ tap: CGPoint, _ size: CGSize, _ t: Date) {
        var best: (Satellite, CGFloat)?
        for s in model.charted {
            guard let p = sub(s, t) else { continue }
            let q = spot(p.lat, p.lon, size), d = hypot(q.x - tap.x, q.y - tap.y)
            if d < 24, d < (best?.1 ?? .infinity) { best = (s, d) }
        }
        if let b = best { model.select(b.0) }
    }

    private func draw(_ ctx: GraphicsContext, _ size: CGSize, _ now: Date) {
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.sky))
        ctx.fill(WorldMapView.land.applying(CGAffineTransform(scaleX: size.width, y: size.height)), with: .color(Theme.deep))
        func line(_ pts: [(Double, Double)], _ c: Color) {
            var p = Path(), last: CGPoint?
            for (la, lo) in pts {
                let q = spot(la, lo, size)
                if let l = last, abs(q.x - l.x) < size.width / 2 { p.addLine(to: q) } else { p.move(to: q) }
                last = q
            }
            ctx.stroke(p, with: .color(c), lineWidth: 2)
        }
        let sel = model.selected, here = sub(sel, now)
        if let p = here {
            if let o = sel.orbit {
                let span = sel.isFixed ? 1440.0 : o.periodMinutes * 1.5
                line(stride(from: 0, through: span, by: sel.isFixed ? 15 : 1).compactMap { m in
                    o.position(now.addingTimeInterval(m * 60)).map { let g = Geo.subPoint($0); return (g.lat, g.lon) }
                }, .white)
            }
            let c = acos(6371 / (6371 + max(1, p.alt))), la0 = p.lat * Geo.rad
            line(stride(from: 0.0, through: 360, by: 3).map { b in
                let k = b * Geo.rad, la = asin(sin(la0) * cos(c) + cos(la0) * sin(c) * cos(k))
                let lo = p.lon + atan2(sin(k) * sin(c) * cos(la0), cos(c) - sin(la0) * sin(la)) / Geo.rad
                return (la / Geo.rad, lo)
            }, Theme.target)
        }
        var movers: [(String, CGPoint)] = [], labels = LabelLayout()
        for s in model.charted where s.id != sel.id {
            guard let p = sub(s, now) else { continue }
            let q = spot(p.lat, p.lon, size)
            ctx.fill(circle(q, s.isFixed ? 2 : 4.5), with: .color(.white))
            labels.reserve(q, s.isFixed ? 2 : 4.5)
            if !s.isFixed { movers.append((s.name, q)) }
        }
        let you = spot(model.observer.lat, model.observer.lon, size)
        labels.reserve(you, 4)
        if let p = here {
            let q = spot(p.lat, p.lon, size)
            labels.reserve(q, 8)
            ctx.fill(circle(q, 7), with: .color(Theme.target))
            ctx.stroke(circle(q, 7), with: .color(.white), lineWidth: 2.5)
            labels.draw(sel.name, at: q, gap: 10, in: ctx, size: size, shade: Theme.deep, reach: 4, always: true)
        }
        ctx.fill(Path(CGRect(x: you.x - 4, y: you.y - 4, width: 8, height: 8)), with: .color(Theme.sun))
        labels.draw("You", at: you, gap: 7, in: ctx, size: size, shade: Theme.deep)
        for (n, q) in movers { labels.draw(n, at: q, gap: 7, in: ctx, size: size, shade: Theme.deep, reach: 5, always: true) }
    }
}
