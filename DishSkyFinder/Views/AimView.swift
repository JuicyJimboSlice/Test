import SwiftUI

struct LocationButton: View {
    @EnvironmentObject var model: AppModel
    var prominent = false
    @State private var showing = false

    var body: some View {
        let o = model.observer
        Button { showing = true } label: {
            Label(prominent ? "Set your location" : o.isExample ? "Set location" : (o.name.isEmpty ? String(format: "%.2f, %.2f", o.lat, o.lon) : o.name), systemImage: "location")
                .labelStyle(.titleAndIcon)
        }
        .sheet(isPresented: $showing) { LocationSheet() }
    }
}

struct AimView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var motion: MotionService
    @EnvironmentObject var location: LocationService
    @State private var editing = false
    @State private var feedback = AimFeedback()

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { time in content(time.date) }
                .navigationTitle(model.selected.name)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .topBarTrailing) { LocationButton() } }
        }
        .sheet(isPresented: $editing) { EditSheet(satellite: model.selected) }
        .onAppear { feedback.prepare(); Diagnostics.note("shown aim") }
    }

    private func content(_ now: Date) -> some View {
        let s = model.selected, o = model.observer, t = s.look(from: o, now)
        let p = motion.pose(declination: model.declination)?.topEdge
        let message = Guide.text(s, pointing: p, target: t)
        return ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text([s.slot, s.info].compactMap { $0 }.joined(separator: ". ") + (o.isExample ? "\nExample location: \(o.name)" : ""))
                    .font(.subheadline).foregroundStyle(.secondary)
                if o.isExample { LocationButton(prominent: true).buttonStyle(.borderedProminent) }
                SkyDisc(satellites: model.charted, selected: s, observer: o, now: now, pointing: p,
                        heading: model.saved.rotates ? (p?.az ?? 0) : 0, onPick: { model.select($0) })
                    .frame(maxWidth: .infinity)
                    .frame(height: 350)
                if !message.isEmpty {
                    Text(message).font(.title3.weight(.semibold)).foregroundStyle(t.el <= 0 ? Theme.warning : Color.primary)
                }
                figures(s, o, t)
                Toggle("Turn chart with phone", isOn: $model.saved.rotates)
                Toggle("Beep and vibrate near target", isOn: $model.saved.feedback)
                details(s, t, p)
                notes(s)
                if s.isFixed && t.el > 0 { dish(t) }
            }
            .padding(.horizontal)
            .padding(.bottom, 24)
        }
        .onReceive(motion.$rows) { _ in
            guard model.tab == .aim, model.saved.feedback, let q = motion.pose(declination: model.declination)?.topEdge else { return }
            let goal = model.selected.look(from: model.observer, Date())
            if goal.el > 0 { feedback.tick(Geo.separation(q, goal)) }
        }
    }

    private func figure(_ title: String, _ value: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(Theme.figure).lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func figures(_ s: Satellite, _ o: Observer, _ t: Look) -> some View {
        HStack(alignment: .top) {
            figure("Azimuth", String(format: "%.1f°", t.az), Geo.point(t.az) + ", true north")
            figure("Elevation", String(format: "%.1f°", t.el), "above horizon")
            if s.usesSkew, let l = s.lon {
                let k = Geo.skew(from: o, lon: l)
                figure("LNB skew", String(format: "%.1f°", abs(k)), abs(k) < 0.05 ? "no turn" : k > 0 ? "clockwise" : "counter-clockwise")
            } else {
                let d = model.distance(t.range)
                figure("Distance", d.value, d.unit)
            }
        }
    }

    private func row(_ a: String, _ b: String) -> some View {
        VStack(spacing: 8) {
            HStack { Text(a); Spacer(); Text(b).fontWeight(.semibold) }
            Divider()
        }
    }

    private func details(_ s: Satellite, _ t: Look, _ p: Look?) -> some View {
        let d = model.declination, far = model.distance(t.range)
        return VStack(spacing: 8) {
            if let p { row("Phone's top edge points to", String(format: "%.0f° / %.0f°", p.az, p.el)) }
            row("Compass reading (magnetic)", String(format: "%.1f°", Geo.norm(t.az - d)))
            row("Magnetic declination here", String(format: "%.1f° ", abs(d)) + (d < 0 ? "W" : "E"))
            if s.usesSkew { row("Distance", far.value + " " + far.unit) }
            if s.drift > 1 { row("Daily drift, north to south", String(format: "±%.1f°", s.drift)) }
            if let e = s.orbit?.epoch { row("Orbit data from", e.formatted(date: .abbreviated, time: .omitted)) }
            if let a = location.headingAccuracy { row("Compass accuracy", String(format: "±%.0f°", a)) }
            if let m = motion.problem { Text(m).font(.footnote).foregroundStyle(.secondary) }
            if motion.sunTrim != nil { Button("Stop using the sun match") { motion.sunTrim = nil } }
        }
    }

    @ViewBuilder private func notes(_ s: Satellite) -> some View {
        let n = model.selectedNotes
        if !n.label.isEmpty { LabeledText(title: "Label", text: n.label) }
        if !n.frequencies.isEmpty { LabeledText(title: "Frequencies", text: n.frequencies) }
        if !n.notes.isEmpty { LabeledText(title: "Notes", text: n.notes) }
        Button(s.mine ? "Edit or delete this satellite" : n.isEmpty ? "Add notes and frequencies" : "Edit notes and frequencies") { editing = true }
            .buttonStyle(.bordered)
        if s.region != .mil, s.orbit == nil, let url = Satbeams.link(s.lon) {
            Link("Channels and coverage on Satbeams", destination: url)
        }
    }

    private func dish(_ t: Look) -> some View {
        let u = model.saved.metric ? "m" : "ft", lean = t.el - model.saved.dishOffset
        return VStack(alignment: .leading, spacing: 10) {
            Text("Dish setup").font(.headline)
            Stepper("Obstacle \(Int(model.saved.obstacle)) \(u) away", value: $model.saved.obstacle, in: 5...500, step: 5)
            Text("Anything \(Int(model.saved.obstacle)) \(u) away toward \(Geo.point(t.az)) must be less than \(Int(model.saved.obstacle * tan(t.el * Geo.rad))) \(u) taller than the dish.")
            Stepper("Dish offset \(String(format: "%.1f", model.saved.dishOffset))°", value: $model.saved.dishOffset, in: 0...45, step: 0.5)
            Text("Dish face leans \(String(format: "%.1f", abs(lean)))° \(lean < 0 ? "forward" : "back") from vertical.")
            Toggle("Metric units", isOn: $model.saved.metric)
            Text("Most small dishes have an offset of about 20 to 26°, printed in the manual. DISH and DIRECTV multi-satellite dishes use their own tilt scale, so take that one setting from the receiver's setup screen. Their signals are circular, so a single-LNB dish needs no skew.")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct LabeledText: View {
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(text).textSelection(.enabled)
        }
    }
}

enum Satbeams {
    /// Positions confirmed to have their own page. Others open the full list.
    private static let known: Set<String> = ["0e", "1e", "2e", "3e", "4e", "5e", "7e", "9e", "10e", "11e", "13e", "16e", "17e", "19e", "20e", "21e", "23e", "99w", "101w", "103w", "119w"]
    static func link(_ lon: Double?) -> URL? {
        guard let lon else { return nil }
        let slug = "\(Int(abs(lon) + 0.21))" + (lon < 0 ? "w" : "e")
        return URL(string: "https://satbeams.com/channels" + (known.contains(slug) ? "/" + slug : ""))
    }
}
