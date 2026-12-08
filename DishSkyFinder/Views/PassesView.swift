import SwiftUI

struct PassesView: View {
    struct Item: Identifiable { let name: String; let pass: Pass; var id: UUID { pass.id } }
    struct Day: Identifiable { let title: String; let items: [Item]; var id: String { title } }
    /// Changes whenever the list needs working out again.
    struct Key: Equatable { let choice: String; let observer: Observer; let epochs: [Date]; let tab: AppTab }

    @EnvironmentObject var model: AppModel
    @State private var choice = ""
    @State private var days: [Day] = []
    @State private var working = true

    private var chosen: [Satellite] { choice.isEmpty ? model.moving.filter(\.naked) : model.moving.filter { $0.id == choice } }

    private var age: String {
        let d = chosen.compactMap { $0.orbit.map { Date().timeIntervalSince($0.epoch) / 86400 } }.max() ?? 0, n = Int(d.rounded())
        return "Next \(choice.isEmpty ? "5 days" : "48 hours"). Orbit data is \(d < 1 ? "less than a day" : n == 1 ? "1 day" : "\(n) days") old" + (d > 10 ? ". Times may be off by minutes." : ".")
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Show", selection: $choice) {
                        Text("Visible by eye").tag("")
                        ForEach(model.moving) { Text($0.name).tag($0.id) }
                    }
                } footer: { Text(age) }
                if working { ProgressView() } else if days.isEmpty {
                    Text(choice.isEmpty ? "No passes you can see by eye in the next 5 days. They need a dark sky with the satellite still in sunlight." : "No passes above 10° in the next 48 hours.")
                }
                ForEach(days) { d in
                    Section { ForEach(d.items) { row($0) } } header: { Text(d.title) }
                }
            }
            .navigationTitle("Passes")
        }
        .task(id: Key(choice: choice, observer: model.observer, epochs: chosen.compactMap { $0.orbit?.epoch }, tab: model.tab)) { await compute() }
    }

    private func row(_ i: Item) -> some View {
        let p = i.pass
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(p.inProgress ? "Now" : p.rise.formatted(date: .omitted, time: .shortened)).font(.title3.weight(.bold))
                Text(i.name + (p.visible && !choice.isEmpty && chosen.first?.naked == true ? ", visible by eye" : "")).fontWeight(.semibold)
                Text("\(Geo.point(p.azRise)) to \(Geo.point(p.azSet)), highest in \(Geo.point(p.azPeak)) at \(p.peak.formatted(date: .omitted, time: .shortened))").font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(Int(p.maxEl.rounded()))° up").fontWeight(.semibold)
                Text("\(max(1, Int((p.set.timeIntervalSince(p.rise) / 60).rounded()))) min").font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func compute() async {
        guard model.tab == .passes else { return }
        if !choice.isEmpty && !model.moving.contains(where: { $0.id == choice }) { choice = ""; return }
        working = true
        let sats = chosen, o = model.observer, eye = choice.isEmpty
        let found = await Task.detached(priority: .userInitiated) { () -> [Day] in
            let items = sats.flatMap { s -> [Item] in
                guard let orbit = s.orbit else { return [] }
                return PassFinder.passes(orbit, from: o, start: Date(), hours: eye ? 120 : 48).filter { !eye || $0.visible }.map { Item(name: s.name, pass: $0) }
            }.sorted { $0.pass.rise < $1.pass.rise }
            var out: [Day] = []
            for (_, g) in Dictionary(grouping: items, by: { Calendar.current.startOfDay(for: $0.pass.rise) }).sorted(by: { $0.key < $1.key }) {
                out.append(Day(title: g[0].pass.rise.formatted(.dateTime.weekday(.wide).month().day()), items: g))
            }
            return out
        }.value
        if Task.isCancelled { return }
        days = found
        working = false
        Diagnostics.note("shown passes, \(found.reduce(0) { $0 + $1.items.count }) listed")
    }
}
