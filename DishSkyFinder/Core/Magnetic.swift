import Foundation

/// World Magnetic Model 2025, valid to late 2029. Gives the angle between true and magnetic north.
struct MagneticModel: Decodable {
    let epoch: Double, n: Int
    let g: [Double], h: [Double], dg: [Double], dh: [Double]

    /// Degrees; positive means a compass points east of true north.
    func declination(_ o: Observer, _ t: Date = Date()) -> Double {
        let years = (Geo.julian(t) - 2451545) / 365.25 + 2000 - epoch
        let lat = max(-89.99, min(89.99, o.lat)), p = Geo.ecef(lat: lat, lon: o.lon), r = p.length
        let gc = asin(p.z / r), ct = sin(gc), st = cos(gc), lon = o.lon * Geo.rad // ct, st: cosine and sine of colatitude
        let count = (n + 1) * (n + 2) / 2
        var P = [Double](repeating: 0, count: count), dP = P
        func i(_ a: Int, _ b: Int) -> Int { a * (a + 1) / 2 + b }
        P[0] = 1
        // Schmidt semi-normalised associated Legendre functions and their colatitude derivatives
        for a in 1...n {
            for m in 0...a {
                if a == m {
                    let k = a == 1 ? 1 : (Double(2 * a - 1) / Double(2 * a)).squareRoot()
                    P[i(a, a)] = k * st * P[i(a - 1, a - 1)]
                    dP[i(a, a)] = k * (st * dP[i(a - 1, a - 1)] + ct * P[i(a - 1, a - 1)])
                } else {
                    let d = Double(a * a - m * m).squareRoot(), k1 = Double(2 * a - 1) / d
                    let k2 = a - 2 >= m ? (Double((a - 1) * (a - 1) - m * m)).squareRoot() / d : 0
                    let q = a - 2 >= m ? P[i(a - 2, m)] : 0, dq = a - 2 >= m ? dP[i(a - 2, m)] : 0
                    P[i(a, m)] = k1 * ct * P[i(a - 1, m)] - k2 * q
                    dP[i(a, m)] = k1 * (ct * dP[i(a - 1, m)] - st * P[i(a - 1, m)]) - k2 * dq
                }
            }
        }
        var north = 0.0, east = 0.0, down = 0.0
        for a in 1...n {
            let f = pow(6371.2 / r, Double(a + 2))
            for m in 0...a {
                let k = i(a, m), G = g[k] + years * dg[k], H = h[k] + years * dh[k], c = cos(Double(m) * lon), s = sin(Double(m) * lon)
                north += f * (G * c + H * s) * dP[k]
                east += f * Double(m) * (G * s - H * c) * P[k] / st
                down -= f * Double(a + 1) * (G * c + H * s) * P[k]
            }
        }
        let psi = gc - lat * Geo.rad // geocentric to geodetic
        return atan2(east, north * cos(psi) - down * sin(psi)) / Geo.rad
    }
}
