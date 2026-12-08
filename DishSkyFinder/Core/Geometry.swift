import Foundation

struct Vec3: Equatable {
    var x: Double, y: Double, z: Double
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(x: a.x - b.x, y: a.y - b.y, z: a.z - b.z) }
    static func * (a: Vec3, k: Double) -> Vec3 { Vec3(x: a.x * k, y: a.y * k, z: a.z * k) }
    func dot(_ b: Vec3) -> Double { x * b.x + y * b.y + z * b.z }
    var length: Double { dot(self).squareRoot() }
}

struct Observer: Codable, Equatable {
    var lat: Double
    var lon: Double
    var name: String
    var isExample = false
}

/// Direction from the observer, degrees from true north and above the horizon, with distance in km.
struct Look { var az: Double; var el: Double; var range: Double = 0 }

struct SubPoint { var lat: Double; var lon: Double; var alt: Double }

enum Geo {
    static let rad = Double.pi / 180
    static let earthRadius = 6378.137
    static let e2 = 0.00669437999

    static func norm(_ a: Double) -> Double { let r = a.truncatingRemainder(dividingBy: 360); return r < 0 ? r + 360 : r }
    static func diff(_ a: Double) -> Double { norm(a + 180) - 180 }

    static func ecef(lat: Double, lon: Double) -> Vec3 {
        let s = sin(lat * rad), c = cos(lat * rad), n = earthRadius / (1 - e2 * s * s).squareRoot()
        return Vec3(x: n * c * cos(lon * rad), y: n * c * sin(lon * rad), z: n * (1 - e2) * s)
    }

    static func look(from o: Observer, to p: Vec3) -> Look {
        let d = p - ecef(lat: o.lat, lon: o.lon)
        let sl = sin(o.lat * rad), cl = cos(o.lat * rad), so = sin(o.lon * rad), co = cos(o.lon * rad)
        let e = -so * d.x + co * d.y
        let n = -sl * co * d.x - sl * so * d.y + cl * d.z
        let u = cl * co * d.x + cl * so * d.y + sl * d.z
        let r = d.length
        return Look(az: norm(atan2(e, n) / rad), el: asin(u / r) / rad, range: r)
    }

    /// A geostationary satellite parked over the equator.
    static func stationary(lon: Double) -> Vec3 { Vec3(x: 42164.17 * cos(lon * rad), y: 42164.17 * sin(lon * rad), z: 0) }

    /// LNB rotation; positive is clockwise when you stand behind the dish facing the satellite.
    static func skew(from o: Observer, lon: Double) -> Double {
        if abs(o.lat) < 0.01 { return diff(o.lon - lon) > 0 ? 90 : -90 }
        return atan(sin((o.lon - lon) * rad) / tan(o.lat * rad)) / rad
    }

    static func subPoint(_ p: Vec3) -> SubPoint {
        let r = hypot(p.x, p.y)
        var la = atan2(p.z, r * (1 - e2))
        for _ in 0..<4 {
            let s = sin(la), n = earthRadius / (1 - e2 * s * s).squareRoot()
            la = atan2(p.z + e2 * n * s, r)
        }
        return SubPoint(lat: la / rad, lon: atan2(p.y, p.x) / rad, alt: p.length - ecef(lat: la / rad, lon: 0).length)
    }

    /// Unit vector (east, north, up) for a direction.
    static func unit(az: Double, el: Double) -> Vec3 {
        Vec3(x: sin(az * rad) * cos(el * rad), y: cos(az * rad) * cos(el * rad), z: sin(el * rad))
    }
    static func direction(_ v: Vec3) -> Look { Look(az: norm(atan2(v.x, v.y) / rad), el: asin(max(-1, min(1, v.z))) / rad) }
    static func separation(_ a: Look, _ b: Look) -> Double {
        acos(max(-1, min(1, unit(az: a.az, el: a.el).dot(unit(az: b.az, el: b.el))))) / rad
    }

    static func julian(_ t: Date) -> Double { t.timeIntervalSince1970 / 86400 + 2440587.5 }

    /// Greenwich sidereal time, radians.
    static func gmst(_ t: Date) -> Double {
        let u = (julian(t) - 2451545) / 36525
        let s = -6.2e-6 * u * u * u + 0.093104 * u * u + (876600 * 3600 + 8640184.812866) * u + 67310.54841
        let g = (s * rad / 240).truncatingRemainder(dividingBy: 2 * .pi)
        return g < 0 ? g + 2 * .pi : g
    }

    static func sun(_ t: Date) -> Vec3 {
        let n = julian(t) - 2451545, g = (357.528 + 0.9856003 * n) * rad
        let l = (280.46 + 0.9856474 * n + 1.915 * sin(g) + 0.02 * sin(2 * g)) * rad, e = 23.439 * rad
        let ra = atan2(cos(e) * sin(l), cos(l)), dec = asin(sin(e) * sin(l)), h = ra - gmst(t), au = 1.496e8
        return Vec3(x: au * cos(dec) * cos(h), y: au * cos(dec) * sin(h), z: au * sin(dec))
    }

    static func isSunlit(_ p: Vec3, _ t: Date) -> Bool {
        let s = sun(t), u = s * (1 / s.length), k = p.dot(u)
        return k > 0 || (p - u * k).length > 6378
    }

    static let compass = ["N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE", "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW"]
    static func point(_ az: Double) -> String { compass[Int((norm(az) / 22.5).rounded()) % 16] }
}

/// The phone's axes expressed as east, north, up. x is the right edge, y the top edge, z out of the screen.
struct Pose {
    var x: Vec3, y: Vec3, z: Vec3

    /// Rows of Core Motion's rotation matrix in its "X magnetic north, Z vertical" frame (x north, y west, z up),
    /// turned clockwise by `turn` degrees to reach true north.
    init(rows: [[Double]], turn: Double) {
        func enu(_ r: [Double]) -> Vec3 {
            let e = -r[1], n = r[0], c = cos(turn * Geo.rad), s = sin(turn * Geo.rad)
            return Vec3(x: e * c + n * s, y: n * c - e * s, z: r[2])
        }
        x = enu(rows[0]); y = enu(rows[1]); z = enu(rows[2])
    }
    var topEdge: Look { Geo.direction(y) }
    var camera: Look { Geo.direction(z * -1) }

    /// Offsets from the middle of a portrait camera picture. `inFront` is false when the direction is behind the camera.
    func project(_ l: Look, focal: Double) -> (dx: Double, dy: Double, inFront: Bool) {
        let v = Geo.unit(az: l.az, el: l.el), a = x.dot(v), b = y.dot(v), depth = -z.dot(v)
        return depth > 0.05 ? (a / depth * focal, -b / depth * focal, true) : (a, -b, false)
    }
}
