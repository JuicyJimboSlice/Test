import SwiftUI

struct SatelliteListView: View {
    enum Filter: Hashable { case region(Region), label(String), mine, inView }
    struct Choice: Identifiable { let id: Filter; let name: String }
    struct Row: Identifiable { let sat: Satellite; let look: Look; var id: String { sat.id } }
    enum Sheet: String, Identifiable { case add, backup, data; var id: String { rawValue } }
    @EnvironmentObject var model: AppModel
    @State private var query = ""
    @State private var filter = Filter.region(.us)
    @State private var sheet: Sheet?

    private var filters: [Choice] {
        var f = [Choice(id: .region(.us), name: "US and Canada TV"), Choice(id: .region(.com), name: "Commercial"), Choice(id: .region(.mil), name: "Military")]
        for l in model.labels { f.append(Choice(id: .label(l), name: l)) }
        f.append(Choice(id: .region(.moving), name: "Moving"))
        f.append(Choice(id: .region(.la), name: "Latin America"))
        f.append(Choice(id: .region(.eu), name: "Europe, Africa"))
        f.append(Choice(id: .region(.asia), name: "Asia Pacific"))
        if !model.saved.custom.isEmpty { f.append(Choice(id: .mine, name: "Added")) }
        if model.liveCount > 0 { f.append(Choice(id: .region(.live), name: "More from CelesTrak")) }
        f.append(Choice(id: .inView, name: "All in view"))
        return f
    }

    /// Falls back to the first group when a label or the Added group no longer exists.
    private var active: Filter { filters.contains { $0.id == filter } ? filter : .region(.us) }

    private func searchText(_ s: Satellite) -> String {
        let n = model.saved.notes[s.id] ?? SatNotes()
        let kind = s.region == .mil ? "military milsat" : s.region == .com ? "commercial" : ""
        let parts: [String] = [s.name, s.info, s.slot ?? "", s.norad ?? "", kind, n.label, n.frequencies, n.notes]
        return parts.joined(separator: " ").lowercased()
    }

    /// Satellites above the horizon first.
    private func rows(_ now: Date) -> [Row] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased(), choice = active
        var up: [Row] = [], down: [Row] = []
        for s in model.satellites {
            let l = s.look(from: model.observer, now), keep: Bool
            if !q.isEmpty {
                keep = searchText(s).contains(q)
            } else {
                switch choice {
                case .region(let r): keep = s.region == r
                case .label(let t): keep = model.saved.notes[s.id]?.label == t
                case .mine: keep = s.mine
                case .inView: keep = l.el > 0
                }
            }
            if !keep { continue }
            if l.el > 0 { up.append(Row(sat: s, look: l)) } else { down.append(Row(sat: s, look: l)) }
        }
        return up + down
    }

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 10)) { time in
                let list = rows(time.date)
                List {
                    Section {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(filters) { f in
                                    if f.id == active && query.isEmpty {
                                        Button(f.name) {}.buttonStyle(.borderedProminent)
                                    } else {
                                        Button(f.name) { filter = f.id; query = "" }.buttonStyle(.bordered)
                                    }
                                }
                            }
                        }
                    }
                    Section {
                        ForEach(list) { item in
                            Button { model.select(item.sat); model.tab = .aim } label: { SatelliteRow(sat: item.sat, look: item.look, label: model.saved.notes[item.sat.id]?.label ?? "") }
                                .buttonStyle(.plain)
                                .swipeActions {
                                    if item.sat.mine { Button("Delete", role: .destructive) { model.delete([item.sat.id]) } }
                                }
                        }
                        if list.isEmpty { Text("No satellites match. Try a longitude such as 119, or add one with the plus button.") }
                    }
                }
                .listStyle(.plain)
            }
            .searchable(text: $query, prompt: "Name, service, longitude or frequency")
            .navigationTitle("Satellites")
            .onAppear { Diagnostics.note("shown satellites") }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Button("Back up or restore", systemImage: "square.and.arrow.up") { sheet = .backup }
                        Button("Data and updates", systemImage: "arrow.clockwise") { sheet = .data }
                    } label: { Image(systemName: "ellipsis.circle").accessibilityLabel("More") }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .add } label: { Image(systemName: "plus").accessibilityLabel("Add a satellite") }
                }
            }
            .sheet(item: $sheet) { s in
                switch s {
                case .add: AddSheet()
                case .backup: BackupSheet()
                case .data: DataSheet()
                }
            }
        }
    }
}

struct SatelliteRow: View {
    let sat: Satellite
    let look: Look
    let label: String

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(sat.name).fontWeight(.semibold)
                Text([sat.slot, sat.info].compactMap { $0 }.joined(separator: ". ")).font(.subheadline).foregroundStyle(.secondary)
                if !label.isEmpty { Text(label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.action) }
            }
            Spacer()
            if look.el > 0 {
                VStack(alignment: .trailing, spacing: 2) {
                    Text("\(Int(look.az.rounded()))° \(Geo.point(look.az))")
                    Text("\(Int(look.el.rounded()))° up").font(.subheadline).foregroundStyle(.secondary)
                }
                .monospacedDigit()
            } else { Text("Not in view").font(.subheadline).foregroundStyle(.secondary) }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
