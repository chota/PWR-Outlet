import CoreLocation
import Foundation
import OutletCore

final class DeviceLocationClient: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending: ((Result<GeoPoint, Error>) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestWhenInUse() {
        manager.requestWhenInUseAuthorization()
    }

    func requestLocation(completion: @escaping (Result<GeoPoint, Error>) -> Void) {
        pending = completion
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            completion(.failure(LocationError.denied))
            pending = nil
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard pending != nil else { return }
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        } else if manager.authorizationStatus != .notDetermined {
            pending?(.failure(LocationError.denied))
            pending = nil
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        pending?(.success(GeoPoint(latitude: location.coordinate.latitude, longitude: location.coordinate.longitude)))
        pending = nil
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        pending?(.failure(error))
        pending = nil
    }
}

enum LocationError: Error {
    case denied
}
