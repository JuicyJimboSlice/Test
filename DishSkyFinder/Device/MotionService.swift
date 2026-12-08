import Foundation
import Combine
import CoreMotion

/// Publishes which way the phone is pointing, 30 times a second.
final class MotionService: ObservableObject {
    @Published private(set) var rows: [[Double]]?
    @Published private(set) var problem: String?
    /// Extra turn in degrees after matching to the sun.
    @Published var sunTrim: Double?
    private let manager = CMMotionManager()

    func setActive(_ on: Bool) {
        guard on else {
            manager.stopDeviceMotionUpdates()
            rows = nil
            return
        }
        guard !manager.isDeviceMotionActive else { return }
        guard manager.isDeviceMotionAvailable, CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical) else {
            problem = "This device has no compass, so the chart stays north-up."
            return
        }
        manager.deviceMotionUpdateInterval = 1.0 / 30
        manager.showsDeviceMovementDisplay = true // lets iOS ask for a figure-eight when the compass needs it
        manager.startDeviceMotionUpdates(using: .xMagneticNorthZVertical, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let m = motion.attitude.rotationMatrix, g = motion.gravity
            let a = [[m.m11, m.m12, m.m13], [m.m21, m.m22, m.m23], [m.m31, m.m32, m.m33]]
            let b = [[m.m11, m.m21, m.m31], [m.m12, m.m22, m.m32], [m.m13, m.m23, m.m33]]
            // Gravity is measured separately, so use it to confirm the matrix is read the right way round.
            func error(_ r: [[Double]]) -> Double { abs(r[0][2] + g.x) + abs(r[1][2] + g.y) + abs(r[2][2] + g.z) }
            self.rows = error(a) <= error(b) ? a : b
        }
    }

    func pose(declination: Double) -> Pose? { rows.map { Pose(rows: $0, turn: sunTrim ?? declination) } }

    /// Call when the sun is centred in the camera picture.
    func matchToSun(_ sun: Look) {
        guard let r = rows else { return }
        sunTrim = Geo.diff(sun.az - Pose(rows: r, turn: 0).camera.az)
    }
}
