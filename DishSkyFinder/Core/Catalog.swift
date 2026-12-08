import Foundation

enum Region: String, Codable { case us, com, mil, la, eu, asia = "as", moving = "mv", live, mine = "my" }

struct Satellite: Identifiable {
    var id: String
    var name: String
    var info: String
    var region: Region
    var lon: Double?          // set for anything that stays near one longitude
    var orbit: Orbit?
    var naked = false         // bright enough to see without a telescope
    var mine = false
    var extra = false         // from the full CelesTrak list, left off the charts to keep them readable

    var isFixed: Bool { lon != nil }
    var drift: Double { isFixed ? (orbit?.inclination ?? 0) : 0 }
    var usesSkew: Bool { isFixed && region != .mil && drift <= 1 }
    var norad: String? { orbit?.norad }

    func position(_ t: Date) -> Vec3? { orbit.map { $0.position(t) } ?? lon.map { Geo.stationary(lon: $0) } }
    func look(from o: Observer, _ t: Date) -> Look { position(t).map { Geo.look(from: o, to: $0) } ?? Look(az: 0, el: -90) }
    var slot: String? { lon.map { Satellite.longitude($0) } }

    static func longitude(_ l: Double) -> String {
        let v = (abs(l) * 10).rounded() / 10
        return (v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)) + "°" + (l < 0 ? "W" : "E")
    }
}

struct CustomSatellite: Codable, Equatable {
    var key: String
    var name: String
    var lon: Double?
    var line1: String?
    var line2: String?
    static func newKey() -> String { "u" + UUID().uuidString.prefix(12).lowercased() }
}

struct SatNotes: Codable, Equatable {
    var label = "", frequencies = "", notes = ""
    var isEmpty: Bool { label.isEmpty && frequencies.isEmpty && notes.isEmpty }
}

struct BuiltIn: Decodable {
    struct Fixed: Decodable { let id, name, info: String; let lon: Double; let region: Region }
    struct Tracked: Decodable { let name, info, line1, line2: String; let region: Region; let naked: Bool }
    struct City: Decodable, Identifiable { let name: String; let lat, lon: Double; var id: String { name } }
    let fixed: [Fixed], tracked: [Tracked], cities: [City]
}

enum Catalog {
    static let militaryNames = try! NSRegularExpression(pattern: "^(WGS|MUOS|UFO |AEHF|MILSTAR|FLTSATCOM|SKYNET|SYRACUSE|SICRAL|COMSATBW|SPAINSAT|ATHENA-FIDUS|XTAR|DSCS|GSAT-7|DSN-|ANASIS|USA \\d|SBIRS|NATO)|\\(USA \\d+\\)|KIRAMEKI", options: .caseInsensitive)

    static func isMilitary(_ n: String) -> Bool { militaryNames.firstMatch(in: n, range: NSRange(n.startIndex..., in: n)) != nil }

    /// Average longitude over a day, so a satellite that traces a figure-eight gets its centre.
    static func meanLongitude(_ o: Orbit, _ t: Date) -> Double? {
        var x = 0.0, y = 0.0
        for h in stride(from: 0.0, to: 24, by: 3) {
            guard let p = o.position(t.addingTimeInterval(h * 3600)) else { return nil }
            let l = atan2(p.y, p.x)
            x += cos(l); y += sin(l)
        }
        return atan2(y, x) / Geo.rad
    }

    static func decodeLive(_ data: Data) -> [Orbit.OMM]? {
        guard let a = try? JSONDecoder().decode([Orbit.OMM].self, from: data), a.count >= 100 else { return nil }
        return a
    }

    static func live(_ omm: [Orbit.OMM], _ t: Date) -> [Satellite] {
        omm.compactMap { m in
            guard let o = Orbit(m), o.isGeosynchronous, let l = meanLongitude(o, t) else { return nil }
            let n = String(m.OBJECT_NAME.prefix(40))
            return Satellite(id: "l" + o.norad, name: n, info: "CelesTrak no. \(o.norad)", region: isMilitary(n) ? .mil : .live, lon: l, orbit: o, extra: true)
        }
    }

    /// Merges built-in satellites, downloaded updates and the person's own entries. Newest orbit data wins.
    static func build(_ b: BuiltIn, live: [Satellite], updates: [String: [String]], custom: [CustomSatellite], _ t: Date) -> [Satellite] {
        let byID = Dictionary(live.compactMap { s in s.norad.map { ($0, s) } }, uniquingKeysWith: { a, _ in a })
        func newest(_ a: String, _ c: String) -> Orbit? {
            guard var best = Orbit(line1: a, line2: c) else { return nil }
            if let u = updates[best.norad], u.count == 2, let o = Orbit(line1: u[0], line2: u[1]), o.norad == best.norad, o.epoch > best.epoch { best = o }
            if let o = byID[best.norad]?.orbit, o.epoch > best.epoch { best = o }
            return best
        }
        func fixedLon(_ o: Orbit) -> Double? { o.isGeosynchronous ? meanLongitude(o, t) : nil }
        let fixed = b.fixed.map { Satellite(id: $0.id, name: $0.name, info: $0.info, region: $0.region, lon: $0.lon) }
        let tracked: [Satellite] = b.tracked.compactMap { s in
            newest(s.line1, s.line2).map { Satellite(id: "l" + $0.norad, name: s.name, info: s.info, region: s.region, lon: fixedLon($0), orbit: $0, naked: s.naked) }
        }
        let mine: [Satellite] = custom.compactMap { c in
            if let l = c.lon { return Satellite(id: c.key, name: c.name, info: "Added by you", region: .mine, lon: l, mine: true) }
            guard let a = c.line1, let d = c.line2, let o = newest(a, d) else { return nil }
            return Satellite(id: c.key, name: c.name, info: "Added by you", region: o.isGeosynchronous ? .mine : .moving, lon: fixedLon(o), orbit: o, mine: true)
        }
        let have = Set((tracked + mine).compactMap { $0.norad })
        return fixed + tracked + mine + live.filter { !have.contains($0.norad ?? "") }
    }
}

/// Backup text, in the same format the web version of Dish Sky Finder uses.
enum Backup {
    struct Contents { var custom: [CustomSatellite]; var notes: [String: SatNotes]; var skipped = 0 }

    static func encode(_ custom: [CustomSatellite], _ notes: [String: SatNotes]) -> String {
        let c: [[String: Any]] = custom.map { s in
            if let l = s.lon { return ["k": s.key, "g": [l, s.name, "Added by you", "my"] as [Any]] }
            return ["k": s.key, "t": [s.name, "Added by you", 0, s.line1 ?? "", s.line2 ?? ""] as [Any]]
        }
        let m = notes.mapValues { ["cat": $0.label, "tp": $0.frequencies, "note": $0.notes] }
        let root: [String: Any] = ["app": "dish-sky-finder", "v": 1, "custom": c, "meta": m]
        guard let d = try? JSONSerialization.data(withJSONObject: root, options: [.sortedKeys]) else { return "" }
        return String(decoding: d, as: UTF8.self)
    }

    static func cut(_ v: Any?, _ n: Int) -> String { String(((v as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).prefix(n)) }

    static func decode(_ text: String) -> Contents? {
        guard let a = text.firstIndex(of: "{"), let b = text.lastIndex(of: "}"), a < b else { return nil }
        let body = String(text[a...b]).replacingOccurrences(of: "\u{201c}", with: "\"").replacingOccurrences(of: "\u{201d}", with: "\"")
        guard let j = (try? JSONSerialization.jsonObject(with: Data(body.utf8))) as? [String: Any], j["app"] as? String == "dish-sky-finder",
              let list = j["custom"] as? [Any], let meta = j["meta"] as? [String: Any] else { return nil }
        var out = Contents(custom: [], notes: [:])
        for e in list {
            let d = e as? [String: Any], k = cut(d?["k"], 80)
            if !k.isEmpty, let g = d?["g"] as? [Any], g.count > 1, let l = (g[0] as? NSNumber)?.doubleValue, abs(l) <= 180, !cut(g[1], 40).isEmpty {
                out.custom.append(CustomSatellite(key: k, name: cut(g[1], 40), lon: l))
            } else if !k.isEmpty, let t = d?["t"] as? [Any], t.count > 4, !cut(t[0], 40).isEmpty, let x = t[3] as? String, let y = t[4] as? String, Orbit(line1: x, line2: y) != nil {
                out.custom.append(CustomSatellite(key: k, name: cut(t[0], 40), line1: x, line2: y))
            } else { out.skipped += 1 }
        }
        for (k, v) in meta {
            guard let m = v as? [String: Any] else { continue }
            let n = SatNotes(label: cut(m["cat"], 24), frequencies: cut(m["tp"], 4000), notes: cut(m["note"], 4000))
            if !n.isEmpty { out.notes[k] = n }
        }
        return out
    }

    /// Adds a backup to what is here. The backup wins where both have the same satellite.
    static func merge(_ b: Contents, into custom: inout [CustomSatellite], _ notes: inout [String: SatNotes]) {
        var incoming = b.notes
        func norad(_ c: CustomSatellite) -> String? { c.line1.map { String($0.dropFirst(2).prefix(5)) } }
        for c in b.custom {
            if let i = custom.firstIndex(where: { $0.key == c.key || (norad(c) != nil && norad($0) == norad(c)) }) {
                let old = custom[i].key
                if old != c.key {
                    if let n = notes.removeValue(forKey: old), incoming[c.key] == nil { incoming[c.key] = n }
                }
                custom[i] = c
            } else { custom.append(c) }
        }
        notes.merge(incoming) { _, new in new }
    }
}
