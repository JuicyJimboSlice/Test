import Foundation
#if canImport(CSGP4)
import CSGP4
#endif

/// One satellite's orbit, propagated with SGP4.
final class Orbit {
    let norad: String
    let epoch: Date
    let revsPerDay: Double
    let inclination: Double
    private let handle: UnsafeMutableRawPointer

    private init?(norad: String, epoch: Date, n: Double, ecc: Double, incl: Double, node: Double, argp: Double, ma: Double, bstar: Double) {
        guard n > 0, ecc >= 0, ecc < 1 else { return nil }
        let r = Geo.rad
        guard let h = dsf_orbit_new(Geo.julian(epoch) - 2433281.5, bstar, 0, 0, ecc, argp * r, incl * r, ma * r, n * 2 * .pi / 1440, node * r) else { return nil }
        handle = h; self.norad = norad; self.epoch = epoch; revsPerDay = n; inclination = incl
    }
    deinit { dsf_orbit_free(handle) }

    var isGeosynchronous: Bool { abs(revsPerDay - 1.0027) < 0.02 }
    var periodMinutes: Double { 1440 / revsPerDay }

    /// Earth-fixed position in km, or nil when the orbit data is too old to use.
    func position(_ t: Date) -> Vec3? {
        var p = [0.0, 0.0, 0.0]
        guard dsf_orbit_position(handle, t.timeIntervalSince(epoch) / 60, &p) == 0 else { return nil }
        let g = Geo.gmst(t)
        return Vec3(x: p[0] * cos(g) + p[1] * sin(g), y: -p[0] * sin(g) + p[1] * cos(g), z: p[2])
    }

    // MARK: Two-line elements

    static func checksumOK(_ line: String) -> Bool {
        let b = Array(line.utf8)
        guard b.count == 69 else { return false }
        let sum = b[0..<68].reduce(0) { $0 + ($1 == 45 ? 1 : ($1 >= 48 && $1 <= 57 ? Int($1) - 48 : 0)) }
        return Int(b[68]) - 48 == sum % 10
    }

    static func trimID(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespaces), z = t.drop { $0 == "0" }
        return z.isEmpty ? t : String(z)
    }

    convenience init?(line1: String, line2: String) {
        guard Orbit.checksumOK(line1), Orbit.checksumOK(line2), line1.hasPrefix("1 "), line2.hasPrefix("2 ") else { return nil }
        let a = Array(line1.utf8), b = Array(line2.utf8)
        func s(_ l: [UInt8], _ i: Int, _ j: Int) -> String { String(decoding: l[i..<j], as: UTF8.self).trimmingCharacters(in: .whitespaces) }
        guard s(a, 2, 7) == s(b, 2, 7),
              let yy = Int(s(a, 18, 20)), let day = Double(s(a, 20, 32)),
              let mant = Double(s(a, 53, 59).isEmpty ? "0" : s(a, 53, 59).replacingOccurrences(of: "+", with: "")),
              let exp = Int(s(a, 59, 61)),
              let incl = Double(s(b, 8, 16)), let node = Double(s(b, 17, 25)), let ecc = Double("0." + s(b, 26, 33)),
              let argp = Double(s(b, 34, 42)), let ma = Double(s(b, 43, 51)), let n = Double(s(b, 52, 63)) else { return nil }
        let year = yy < 57 ? 2000 + yy : 1900 + yy
        guard let jan1 = Orbit.utc(year, 1, 1) else { return nil }
        self.init(norad: Orbit.trimID(s(a, 2, 7)), epoch: jan1.addingTimeInterval((day - 1) * 86400), n: n, ecc: ecc, incl: incl, node: node, argp: argp, ma: ma, bstar: mant * 1e-5 * pow(10, Double(exp)))
    }

    static func utc(_ y: Int, _ m: Int, _ d: Int) -> Date? {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c.date(from: DateComponents(year: y, month: m, day: d))
    }

    /// Finds a name and a valid pair of lines in pasted or downloaded text.
    static func parseTLE(_ text: String) -> (name: String?, line1: String, line2: String)? {
        let lines = text.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let i = lines.firstIndex(where: { $0.hasPrefix("1 ") }), i + 1 < lines.count, Orbit(line1: lines[i], line2: lines[i + 1]) != nil else { return nil }
        var name = i > 0 ? lines[i - 1] : nil
        if let n = name, n.hasPrefix("0 ") { name = String(n.dropFirst(2)) }
        return (name, lines[i], lines[i + 1])
    }

    // MARK: CelesTrak JSON

    struct OMM: Decodable {
        let OBJECT_NAME: String, EPOCH: String, NORAD_CAT_ID: Int
        let MEAN_MOTION: Double, ECCENTRICITY: Double, INCLINATION: Double, RA_OF_ASC_NODE: Double
        let ARG_OF_PERICENTER: Double, MEAN_ANOMALY: Double, BSTAR: Double
    }

    convenience init?(_ o: OMM) {
        let parts = o.EPOCH.replacingOccurrences(of: "Z", with: "").components(separatedBy: CharacterSet(charactersIn: "-T:"))
        guard parts.count == 6, let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]), let h = Double(parts[3]),
              let mi = Double(parts[4]), let s = Double(parts[5]), let day = Orbit.utc(y, m, d) else { return nil }
        self.init(norad: String(o.NORAD_CAT_ID), epoch: day.addingTimeInterval(h * 3600 + mi * 60 + s), n: o.MEAN_MOTION, ecc: o.ECCENTRICITY, incl: o.INCLINATION, node: o.RA_OF_ASC_NODE, argp: o.ARG_OF_PERICENTER, ma: o.MEAN_ANOMALY, bstar: o.BSTAR)
    }
}

struct Pass: Identifiable {
    let id = UUID()
    var rise: Date, set: Date, peak: Date
    var maxEl: Double, azRise: Double, azPeak: Double, azSet: Double
    var visible: Bool
    var inProgress: Bool
}

enum PassFinder {
    static func passes(_ orbit: Orbit, from o: Observer, start: Date, hours: Double, minEl: Double = 10) -> [Pass] {
        let step = 20.0, horizon = start.addingTimeInterval(hours * 3600)
        func f(_ t: Date) -> Look { orbit.position(t).map { Geo.look(from: o, to: $0) } ?? Look(az: 0, el: -90) }
        func edge(_ a: Date, _ b: Date) -> Date {
            var a = a, b = b
            let up = f(b).el > 0
            while b.timeIntervalSince(a) > 0.5 {
                let m = a.addingTimeInterval(b.timeIntervalSince(a) / 2)
                if (f(m).el > 0) == up { b = m } else { a = m }
            }
            return b
        }
        var out: [Pass] = [], t = start, prev = f(start).el > 0
        var rise: Date? = prev ? start : nil, best = -90.0, peak = start, now = prev
        while t < horizon || rise != nil {
            if t > horizon.addingTimeInterval(6 * 3600) { break }
            let l = f(t), up = l.el > 0
            if up && !prev { rise = edge(t.addingTimeInterval(-step), t); best = -90; now = false }
            if up && l.el > best { best = l.el; peak = t }
            if !up, prev, let r = rise {
                let s = edge(t.addingTimeInterval(-step), t)
                if best >= minEl {
                    var vis = false, q = r
                    while q < s && !vis {
                        if f(q).el > 10, Geo.look(from: o, to: Geo.sun(q)).el < -6, let p = orbit.position(q), Geo.isSunlit(p, q) { vis = true }
                        q = q.addingTimeInterval(step)
                    }
                    out.append(Pass(rise: r, set: s, peak: peak, maxEl: best, azRise: f(r).az, azPeak: f(peak).az, azSet: f(s).az, visible: vis, inProgress: now))
                }
                rise = nil
            }
            prev = up
            t = t.addingTimeInterval(step)
        }
        return out
    }
}
