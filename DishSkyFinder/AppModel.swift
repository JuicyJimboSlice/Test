import Foundation
import Combine

/// Everything the screens share: the satellite list, what is selected, saved settings and downloads.
final class AppModel: ObservableObject {
    struct Saved: Codable {
        var observer = Observer(lat: 39.1, lon: -94.58, name: "Kansas City", isExample: true)
        var selectedID = "g-101DIRECTV 101"
        var custom: [CustomSatellite] = []
        var notes: [String: SatNotes] = [:]
        var updates: [String: [String]] = [:]
        var movingUpdated: Date?
        var liveUpdated: Date?
        var source = ""
        var metric = false
        var obstacle = 30.0
        var dishOffset = 22.5
        var rotates = true
        var feedback = false
    }

    @Published var saved: Saved { didSet { save() } }
    @Published private(set) var satellites: [Satellite] = []
    @Published private(set) var liveCount = 0
    @Published private(set) var declination = 0.0
    @Published private(set) var status = ""
    @Published private(set) var isUpdating = false
    @Published var tab = AppTab.aim
    @Published var saveFailed = false

    let builtIn: BuiltIn
    private let magnetic: MagneticModel
    private let folder: URL
    private var live: [Satellite] = []

    init() {
        func resource<T: Decodable>(_ name: String, _ type: T.Type) -> T {
            let url = Bundle.main.url(forResource: name, withExtension: "json")!
            return try! JSONDecoder().decode(type, from: Data(contentsOf: url))
        }
        builtIn = resource("satellites", BuiltIn.self)
        magnetic = resource("wmm2025", MagneticModel.self)
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent("state.json")
        if let d = try? Data(contentsOf: file) {
            if let s = try? JSONDecoder().decode(Saved.self, from: d) {
                saved = s
            } else {
                // Keep an unreadable file aside instead of overwriting it.
                try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("state-unreadable-\(Int(Date().timeIntervalSince1970)).json"))
                saved = Saved()
            }
        } else { saved = Saved() }
        if let d = try? Data(contentsOf: folder.appendingPathComponent("celestrak-geo.json")), let o = Catalog.decodeLive(d) {
            live = Catalog.live(o, Date())
        }
        rebuild()
        declination = magnetic.declination(saved.observer)
        #if DEBUG
        // Lets the build server open a given screen for screenshots: -startTab map
        let tabs: [String: AppTab] = ["camera": .camera, "satellites": .satellites, "map": .map, "passes": .passes]
        if let t = UserDefaults.standard.string(forKey: "startTab").flatMap({ tabs[$0] }) { tab = t }
        #endif
    }

    private func save() {
        do {
            try JSONEncoder().encode(saved).write(to: folder.appendingPathComponent("state.json"), options: .atomic)
        } catch { saveFailed = true }
    }

    private func rebuild() {
        satellites = Catalog.build(builtIn, live: live, updates: saved.updates, custom: saved.custom, Date())
        liveCount = live.count
    }

    var observer: Observer { saved.observer }
    var selected: Satellite { satellites.first { $0.id == saved.selectedID } ?? satellites[0] }
    var selectedNotes: SatNotes { saved.notes[selected.id] ?? SatNotes() }
    /// Satellites drawn on charts. The full CelesTrak list would bury the rest.
    var charted: [Satellite] { satellites.filter { !$0.extra } }
    var moving: [Satellite] { satellites.filter { !$0.isFixed && $0.orbit != nil } }
    var labels: [String] {
        let ids = Set(satellites.map(\.id))
        return Set(saved.notes.filter { ids.contains($0.key) && !$0.value.label.isEmpty }.map(\.value.label)).sorted()
    }

    func select(_ s: Satellite) { saved.selectedID = s.id }

    func setObserver(_ o: Observer) {
        saved.observer = o
        declination = magnetic.declination(o)
    }

    func distance(_ km: Double) -> (value: String, unit: String) {
        let v = saved.metric ? km : km / 1.609344
        return (Int(v.rounded()).formatted(), saved.metric ? "km" : "mi")
    }

    // MARK: The person's own satellites and notes

    func add(_ c: CustomSatellite) {
        saved.custom.append(c)
        rebuild()
        saved.selectedID = c.key
        tab = .aim
    }

    /// Nil when the orbit is fine to add, otherwise the reason it isn't.
    func duplicate(norad: String, ignoring key: String? = nil) -> Bool {
        satellites.contains { $0.norad == norad && !$0.extra && $0.id != key }
    }

    func apply(_ c: CustomSatellite?, notes n: SatNotes, to id: String) {
        var s = saved
        if let c, let i = s.custom.firstIndex(where: { $0.key == id }) {
            if s.custom[i].line1 != c.line1, let l = c.line1, l.count > 7 { s.updates[Orbit.trimID(String(l.dropFirst(2).prefix(5)))] = nil }
            s.custom[i] = c
        }
        s.notes[id] = n.isEmpty ? nil : n
        saved = s
        rebuild()
    }

    func delete(_ ids: Set<String>) {
        var s = saved
        s.custom.removeAll { ids.contains($0.key) }
        for id in ids { s.notes[id] = nil }
        saved = s
        rebuild()
    }

    var backupText: String { Backup.encode(saved.custom, saved.notes) }

    func restore(_ text: String) -> String {
        guard let b = Backup.decode(text) else { return "That isn't a complete backup. Copy all of it, from the first { to the last }." }
        var s = saved
        Backup.merge(b, into: &s.custom, &s.notes)
        saved = s
        rebuild()
        return "Restored \(b.custom.count) added and \(b.notes.count) with notes or labels." + (b.skipped > 0 ? " Skipped \(b.skipped) damaged." : "")
    }

    // MARK: Downloads

    private func get(_ address: String) async -> Data? {
        guard let url = URL(string: address) else { return nil }
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        r.setValue("DishSkyFinder/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        guard let (d, resp) = try? await URLSession.shared.data(for: r), (resp as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return d
    }

    /// Looks one satellite up by catalog number: CelesTrak first, then the public TLE API.
    func lookUp(_ norad: String) async -> (name: String?, line1: String, line2: String, source: String)? {
        func ok(_ t: (name: String?, line1: String, line2: String)) -> Bool { Orbit(line1: t.line1, line2: t.line2)?.norad == Orbit.trimID(norad) }
        if let d = await get("https://celestrak.org/NORAD/elements/gp.php?CATNR=\(norad)&FORMAT=tle"), let t = Orbit.parseTLE(String(decoding: d, as: UTF8.self)), ok(t) {
            return (t.name, t.line1, t.line2, "CelesTrak")
        }
        struct Reply: Decodable { let name, line1, line2: String }
        if let d = await get("https://tle.ivanstanojevic.me/api/tle/\(norad)"), let r = try? JSONDecoder().decode(Reply.self, from: d), ok((r.name, r.line1, r.line2)) {
            return (r.name, r.line1, r.line2, "TLE API")
        }
        return nil
    }

    @MainActor
    func update(force: Bool) async {
        if isUpdating { return }
        // CelesTrak publishes every 2 hours and asks apps not to download more often than that.
        func due(_ last: Date?, _ hours: Double) -> Bool { last.map { Date().timeIntervalSince($0) > (force ? 2 : hours) * 3600 } ?? true }
        let wantLive = due(saved.liveUpdated, 24), wantMoving = due(saved.movingUpdated, 12)
        guard wantLive || wantMoving else {
            if force { status = "Already up to date. CelesTrak publishes every 2 hours." }
            return
        }
        isUpdating = true
        status = ""
        var problems: [String] = []
        if wantLive {
            if let d = await get("https://celestrak.org/NORAD/elements/gp.php?GROUP=geo&FORMAT=json"), let o = Catalog.decodeLive(d) {
                try? d.write(to: folder.appendingPathComponent("celestrak-geo.json"), options: .atomic)
                live = Catalog.live(o, Date())
                saved.liveUpdated = Date()
            } else { problems.append("the full CelesTrak list") }
        }
        if wantMoving {
            let ids = satellites.filter { $0.orbit != nil && (!$0.isFixed || $0.mine) }.compactMap(\.norad)
            var found: [String: [String]] = [:], source = ""
            for id in ids {
                if let t = await lookUp(id) { found[id] = [t.line1, t.line2]; source = t.source }
            }
            var s = saved
            s.updates.merge(found) { _, new in new }
            if found.count == ids.count { s.movingUpdated = Date(); s.source = source } else { problems.append("\(ids.count - found.count) of \(ids.count) moving satellites") }
            saved = s
        }
        rebuild()
        status = problems.isEmpty ? "" : "Couldn't update " + problems.joined(separator: " or ") + ". Using saved data."
        isUpdating = false
        Diagnostics.note("update: \(liveCount) from CelesTrak, moving \(saved.movingUpdated == nil ? "not updated" : "updated from " + saved.source). \(status)")
    }
}

/// Progress notes for the build server. Does nothing in the released app.
enum Diagnostics {
    static func note(_ text: String) {
        #if DEBUG
        guard UserDefaults.standard.string(forKey: "startTab") != nil else { return }
        let file = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("diagnostics.txt")
        let old = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        try? (old + text + "\n").write(to: file, atomically: true, encoding: .utf8)
        #endif
    }
}
