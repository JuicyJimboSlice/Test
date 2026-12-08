import SwiftUI
import UIKit

struct CameraView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var motion: MotionService
    @EnvironmentObject var location: LocationService
    @StateObject private var camera = CameraService()
    @State private var feedback = AimFeedback()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.ignoresSafeArea()
            if let why = problem {
                VStack(spacing: 14) {
                    Text(why).multilineTextAlignment(.center)
                    if camera.state == .denied { Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.borderedProminent) }
                }
                .foregroundStyle(.white).padding(32).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // The picture and the marks share one frame so they line up.
                ZStack {
                    CameraPreview(session: camera.session)
                    Canvas { ctx, size in overlay(ctx, size) }
                }
                .ignoresSafeArea()
                panel
            }
        }
        .onAppear { camera.start(); feedback.prepare(); Diagnostics.note("shown camera") }
        .onChange(of: camera.state) { _, s in Diagnostics.note("camera \(s)") }
        .onDisappear { camera.stop() }
        .onChange(of: phase) { _, p in
            guard model.tab == .camera else { return }
            if p == .active { camera.start() } else if p == .background { camera.stop() }
        }
        .onReceive(motion.$rows) { _ in
            guard model.tab == .camera, model.saved.feedback, let q = motion.pose(declination: model.declination)?.camera else { return }
            let t = model.selected.look(from: model.observer, Date())
            if t.el > 0 { feedback.tick(Geo.separation(q, t)) }
        }
    }

    private var problem: String? {
        switch camera.state {
        case .denied: return "Camera access is off. Allow it in Settings to see satellites over the live picture."
        case .failed(let why): return why
        case .idle, .running: return nil
        }
    }

    private var panel: some View {
        let now = Date(), t = model.selected.look(from: model.observer, now), sun = Geo.look(from: model.observer, to: Geo.sun(now))
        let p = motion.pose(declination: model.declination)?.camera
        let note = motion.sunTrim != nil ? "Matched to the sun" : (location.headingAccuracy ?? 0) > 15 ? "Compass is only good to ±\(Int(location.headingAccuracy ?? 0))°. Move away from metal." : model.observer.isExample ? "Using an example location. Set yours on the Aim tab." : ""
        return VStack(alignment: .leading, spacing: 8) {
            Text(model.selected.name).font(.headline)
            Text(motion.problem ?? Guide.text(model.selected, pointing: p, target: t)).fontWeight(.semibold)
            if !note.isEmpty { Text(note).font(.footnote) }
            HStack {
                if sun.el > 3 { Button("Match to sun") { motion.matchToSun(sun) }.buttonStyle(.borderedProminent) }
                if motion.sunTrim != nil { Button("Reset compass") { motion.sunTrim = nil }.buttonStyle(.bordered) }
            }
            if sun.el > 3 && motion.sunTrim == nil {
                Text("If the marks look off, center the sun on the cross and tap Match to sun. Look only at the screen.").font(.footnote)
            }
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.02, green: 0.1, blue: 0.14).opacity(0.82), in: RoundedRectangle(cornerRadius: 12))
        .padding()
    }

    private func overlay(_ ctx: GraphicsContext, _ size: CGSize) {
        guard let pose = motion.pose(declination: model.declination) else { return }
        let now = Date(), o = model.observer, f = camera.focal(in: size), mid = CGPoint(x: size.width / 2, y: size.height / 2)
        let shade = Color(red: 0.02, green: 0.1, blue: 0.14)
        func spot(_ l: Look) -> CGPoint? {
            let q = pose.project(l, focal: f)
            return q.inFront ? CGPoint(x: mid.x + CGFloat(q.dx), y: mid.y + CGFloat(q.dy)) : nil
        }
        func line(_ looks: [Look], _ c: Color, _ w: CGFloat) {
            var p = Path(), on = false
            for l in looks {
                guard let q = spot(l), abs(q.x) < size.width * 4, abs(q.y) < size.height * 4 else { on = false; continue }
                if on { p.addLine(to: q) } else { p.move(to: q) }
                on = true
            }
            ctx.stroke(p, with: .color(c), lineWidth: w)
        }
        func inside(_ p: CGPoint) -> Bool { p.x > 10 && p.y > 10 && p.x < size.width - 10 && p.y < size.height - 10 }

        line(stride(from: 0.0, through: 360, by: 3).map { Look(az: $0, el: 0) }, .white.opacity(0.7), 2)
        line(stride(from: -81.0, through: 81, by: 1.5).map { Geo.look(from: o, to: Geo.stationary(lon: o.lon + $0)) }.filter { $0.el > -2 }, Color(red: 0.49, green: 0.78, blue: 0.95), 3)

        var labels = LabelLayout()
        let sel = model.selected, t = sel.look(from: o, now)
        if t.el > 0 {
            if let p = spot(t), inside(p) {
                ctx.stroke(circle(p, 20), with: .color(Theme.target), lineWidth: 4)
                labels.draw(sel.name, at: p, gap: 25, in: ctx, size: size, shade: shade, reach: 4, always: true)
                labels.taken.append(CGRect(x: p.x - 22, y: p.y - 22, width: 44, height: 44))
            } else {
                let q = pose.project(t, focal: f), a = CGFloat(atan2(q.dy, q.dx)), r = min(size.width, size.height) * 0.36
                var arrow = Path()
                arrow.move(to: CGPoint(x: 22, y: 0))
                arrow.addLine(to: CGPoint(x: -12, y: -16))
                arrow.addLine(to: CGPoint(x: -12, y: 16))
                arrow.closeSubpath()
                let place = CGAffineTransform(translationX: mid.x + r * cos(a), y: mid.y + r * sin(a)).rotated(by: a)
                ctx.fill(arrow.applying(place), with: .color(Theme.target))
            }
        }
        let sun = Geo.look(from: o, to: Geo.sun(now))
        if sun.el > 0, let p = spot(sun), inside(p) {
            ctx.stroke(circle(p, 16), with: .color(Theme.sun), lineWidth: 3)
            labels.draw("Sun", at: p, gap: 20, in: ctx, size: size, shade: shade)
        }
        for s in model.charted where s.id != sel.id {
            let l = s.look(from: o, now)
            guard l.el > 0, let p = spot(l), inside(p) else { continue }
            ctx.fill(circle(p, 5), with: .color(.white))
            labels.draw(s.name, at: p, gap: 9, in: ctx, size: size, shade: shade)
        }
        var cross = Path()
        cross.move(to: CGPoint(x: mid.x - 14, y: mid.y)); cross.addLine(to: CGPoint(x: mid.x + 14, y: mid.y))
        cross.move(to: CGPoint(x: mid.x, y: mid.y - 14)); cross.addLine(to: CGPoint(x: mid.x, y: mid.y + 14))
        ctx.stroke(cross, with: .color(.white), lineWidth: 2)
    }
}
