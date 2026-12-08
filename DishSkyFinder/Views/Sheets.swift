import SwiftUI
import UIKit

func parseNumber(_ s: String) -> Double? {
    let t = s.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{2212}", with: "-").replacingOccurrences(of: ",", with: ".")
    return Double(t)
}

struct LocationSheet: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var location: LocationService
    @Environment(\.dismiss) private var dismiss
    @State private var lat = ""
    @State private var lon = ""
    @State private var problem = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { location.locate { model.setObserver($0); dismiss() } } label: {
                        HStack { Label("Use my location", systemImage: "location.fill"); Spacer(); if location.isLocating { ProgressView() } }
                    }
                    if let p = location.problem { Text(p).foregroundStyle(Theme.warning) }
                }
                Section {
                    TextField("Latitude", text: $lat).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $lon).keyboardType(.numbersAndPunctuation)
                    if !problem.isEmpty { Text(problem).foregroundStyle(Theme.warning) }
                    Button("Use these coordinates") {
                        guard let a = parseNumber(lat), let b = parseNumber(lon), abs(a) <= 90, abs(b) <= 180 else {
                            problem = "Latitude runs from -90 to 90 and longitude from -180 to 180."
                            return
                        }
                        model.setObserver(Observer(lat: a, lon: b, name: ""))
                        dismiss()
                    }
                } header: { Text("Coordinates") } footer: { Text("South and west are negative. Aiming needs coordinates within about 10 miles.") }
                Section {
                    ForEach(model.builtIn.cities) { c in
                        Button(c.name) { model.setObserver(Observer(lat: c.lat, lon: c.lon, name: c.name)); dismiss() }
                    }
                } header: { Text("Cities") }
            }
            .navigationTitle("Your location")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .onAppear { lat = String(format: "%.4f", model.observer.lat); lon = String(format: "%.4f", model.observer.lon) }
        }
    }
}

struct AddSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var number = ""
    @State private var name = ""
    @State private var lon = ""
    @State private var tle = ""
    @State private var searching = false
    @State private var numberProblem = ""
    @State private var fixedProblem = ""
    @State private var tleProblem = ""

    private func find() {
        let id = Orbit.trimID(number)
        guard !id.isEmpty, id.allSatisfy({ $0.isASCII && $0.isNumber }) else { numberProblem = "Enter digits only, such as 25544."; return }
        if model.duplicate(norad: id) { numberProblem = "That satellite is already in the list."; return }
        searching = true
        numberProblem = ""
        Task { @MainActor in
            let t = await model.lookUp(id)
            searching = false
            guard let t else { numberProblem = "No orbit data found for that number, or you're offline."; return }
            model.add(CustomSatellite(key: CustomSatellite.newKey(), name: String((t.name ?? "Satellite \(id)").prefix(40)), line1: t.line1, line2: t.line2))
            dismiss()
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("NORAD catalog number", text: $number).keyboardType(.numberPad)
                    if !numberProblem.isEmpty { Text(numberProblem).foregroundStyle(Theme.warning) }
                    Button { find() } label: { HStack { Text("Find and add"); Spacer(); if searching { ProgressView() } } }.disabled(searching)
                } header: { Text("Look up by number") }
                Section {
                    TextField("Name", text: $name)
                    TextField("Orbital longitude", text: $lon).keyboardType(.numbersAndPunctuation)
                    if !fixedProblem.isEmpty { Text(fixedProblem).foregroundStyle(Theme.warning) }
                    Button("Add fixed satellite") {
                        let n = Backup.cut(name, 40)
                        guard !n.isEmpty, let l = parseNumber(lon), abs(l) <= 180 else { fixedProblem = "Enter a name and a longitude from -180 to 180."; return }
                        model.add(CustomSatellite(key: CustomSatellite.newKey(), name: n, lon: l))
                        dismiss()
                    }
                } header: { Text("Fixed satellite") } footer: { Text("West is negative. 97°W is -97.") }
                Section {
                    TextField("Name, then the two lines", text: $tle, axis: .vertical).lineLimit(3...6).font(.system(.footnote, design: .monospaced))
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    if !tleProblem.isEmpty { Text(tleProblem).foregroundStyle(Theme.warning) }
                    Button("Add from orbit data") {
                        guard let t = Orbit.parseTLE(tle), let o = Orbit(line1: t.line1, line2: t.line2) else { tleProblem = "Those lines don't pass the TLE checksum. Copy both full 69-character lines."; return }
                        if model.duplicate(norad: o.norad) { tleProblem = "That satellite is already in the list."; return }
                        model.add(CustomSatellite(key: CustomSatellite.newKey(), name: String((t.name ?? "Satellite \(o.norad)").prefix(40)), line1: t.line1, line2: t.line2))
                        dismiss()
                    }
                } header: { Text("Paste orbit data (TLE)") }
            }
            .navigationTitle("Add a satellite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct EditSheet: View {
    let satellite: Satellite
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var lon = ""
    @State private var tle = ""
    @State private var notes = SatNotes()
    @State private var problem = ""
    @State private var confirming = false

    private var entry: CustomSatellite? { model.saved.custom.first { $0.key == satellite.id } }

    private func save() {
        var c = entry
        if c != nil {
            let n = Backup.cut(name, 40)
            if n.isEmpty { problem = "Give it a name."; return }
            c?.name = n
            if c?.lon != nil {
                guard let l = parseNumber(lon), abs(l) <= 180 else { problem = "Longitude runs from -180 to 180. West is negative."; return }
                c?.lon = l
            } else {
                guard let t = Orbit.parseTLE(tle), let o = Orbit(line1: t.line1, line2: t.line2) else { problem = "The orbit data doesn't pass its checksum. Copy both full 69-character lines."; return }
                if model.duplicate(norad: o.norad, ignoring: satellite.id) { problem = "That orbit belongs to a satellite already in the list."; return }
                c?.line1 = t.line1
                c?.line2 = t.line2
            }
        }
        model.apply(c, notes: SatNotes(label: Backup.cut(notes.label, 24), frequencies: Backup.cut(notes.frequencies, 4000), notes: Backup.cut(notes.notes, 4000)), to: satellite.id)
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Form {
                if let e = entry {
                    Section {
                        TextField("Name", text: $name)
                        if e.lon != nil {
                            TextField("Orbital longitude", text: $lon).keyboardType(.numbersAndPunctuation)
                        } else {
                            TextField("Orbit data", text: $tle, axis: .vertical).lineLimit(2...6).font(.system(.footnote, design: .monospaced))
                                .autocorrectionDisabled().textInputAutocapitalization(.never)
                        }
                    } header: { Text("Satellite") }
                }
                if !problem.isEmpty { Text(problem).foregroundStyle(Theme.warning) }
                Section {
                    TextField("Such as RV or Field site", text: $notes.label)
                } header: { Text("Label, for grouping") }
                Section {
                    TextField("12177 MHz, V, 23000", text: $notes.frequencies, axis: .vertical).lineLimit(3...10)
                } header: { Text("Frequencies, one per line") }
                Section {
                    TextField("Anything worth remembering", text: $notes.notes, axis: .vertical).lineLimit(3...10)
                } header: { Text("Notes") }
                if entry != nil { Section { Button("Delete satellite", role: .destructive) { confirming = true } } }
            }
            .navigationTitle(satellite.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save") { save() } }
            }
            .confirmationDialog("Delete \(satellite.name) and its notes?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { model.delete([satellite.id]); dismiss() }
            }
            .onAppear {
                name = satellite.name
                lon = entry?.lon.map { String($0) } ?? ""
                tle = [entry?.line1, entry?.line2].compactMap { $0 }.joined(separator: "\n")
                notes = model.saved.notes[satellite.id] ?? SatNotes()
            }
        }
    }
}

struct BackupSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var result = ""
    @State private var confirming = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.saved.custom.isEmpty && model.saved.notes.isEmpty {
                        Text("Nothing to back up yet. Add a satellite or some notes first.")
                    } else {
                        ShareLink(item: model.backupText) { Label("Share backup", systemImage: "square.and.arrow.up") }
                        Button("Copy backup") { UIPasteboard.general.string = model.backupText; result = "Backup copied." }
                    }
                } footer: { Text("Includes the satellites you added and all your notes, frequencies and labels. It isn't encrypted.") }
                Section {
                    TextField("Paste a backup", text: $text, axis: .vertical).lineLimit(3...6).font(.system(.footnote, design: .monospaced))
                        .autocorrectionDisabled().textInputAutocapitalization(.never)
                    Button("Restore") { result = model.restore(text); if result.hasPrefix("Restored") { text = "" } }.disabled(text.isEmpty)
                } header: { Text("Restore") } footer: { Text("Works with backups from the web version too. Restoring adds to what's here. Where both have the same satellite, the backup wins.") }
                if !result.isEmpty { Text(result).fontWeight(.semibold) }
                if !model.saved.custom.isEmpty { Section { Button("Remove every satellite I added", role: .destructive) { confirming = true } } }
            }
            .navigationTitle("Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Remove all \(model.saved.custom.count) satellites you added, and their notes?", isPresented: $confirming, titleVisibility: .visible) {
                Button("Remove all", role: .destructive) { model.delete(Set(model.saved.custom.map(\.key))) }
            }
        }
    }
}

struct DataSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss

    private func when(_ d: Date?) -> String { d?.formatted(date: .abbreviated, time: .shortened) ?? "Not yet" }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Full CelesTrak list", value: model.liveCount > 0 ? "\(model.liveCount) satellites" : "Not downloaded")
                    LabeledContent("List updated", value: when(model.saved.liveUpdated))
                    LabeledContent("Moving satellites updated", value: when(model.saved.movingUpdated))
                    if !model.saved.source.isEmpty { LabeledContent("From", value: model.saved.source) }
                    Button { Task { await model.update(force: true) } } label: { HStack { Text("Update now"); Spacer(); if model.isUpdating { ProgressView() } } }.disabled(model.isUpdating)
                    if !model.status.isEmpty { Text(model.status) }
                }
                Section {
                    Text("Orbits come from CelesTrak, which republishes US Space Force tracking data, with the public TLE API as backup. Built-in orbit data is from Dec 8, 2026.")
                    Text("Fixed positions were checked against DishPointer and KingOfSat on Dec 8, 2026. Channel links open Satbeams.")
                    Text("Military positions are the publicly released ones. Classified satellites are not listed.")
                    Text("Orbit math is David Vallado's SGP4. Magnetic north uses the World Magnetic Model 2025, valid to November 2029.")
                } header: { Text("Sources") }
            }
            .navigationTitle("Data and updates")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
