import Foundation
import Combine
import CoreLocation

/// One-off location fixes, plus how accurate the compass thinks it is.
final class LocationService: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var isLocating = false
    @Published private(set) var problem: String?
    @Published private(set) var headingAccuracy: Double?
    private let manager = CLLocationManager()
    private var completion: ((Observer) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.headingFilter = 5
    }

    func setHeading(_ on: Bool) {
        guard CLLocationManager.headingAvailable() else { return }
        if on { manager.startUpdatingHeading() } else { manager.stopUpdatingHeading() }
    }

    func locate(_ done: @escaping (Observer) -> Void) {
        completion = done
        problem = nil
        isLocating = true
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: fail("Location is turned off for this app. Allow it in Settings, or enter coordinates.")
        default: manager.requestLocation()
        }
    }

    private func fail(_ s: String) { problem = s; isLocating = false; completion = nil }

    func locationManagerDidChangeAuthorization(_ m: CLLocationManager) {
        guard isLocating else { return }
        switch m.authorizationStatus {
        case .notDetermined: break
        case .denied, .restricted: fail("Location is turned off for this app. Allow it in Settings, or enter coordinates.")
        default: m.requestLocation()
        }
    }

    func locationManager(_ m: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let c = locations.last?.coordinate else { return }
        isLocating = false
        completion?(Observer(lat: c.latitude, lon: c.longitude, name: "My location"))
        completion = nil
    }

    func locationManager(_ m: CLLocationManager, didFailWithError error: Error) {
        if isLocating { fail("Couldn't get your location. Try again outdoors, or enter coordinates.") }
    }

    func locationManager(_ m: CLLocationManager, didUpdateHeading h: CLHeading) {
        headingAccuracy = h.headingAccuracy >= 0 ? h.headingAccuracy : nil
    }

    func locationManagerShouldDisplayHeadingCalibration(_ m: CLLocationManager) -> Bool { true }
}
