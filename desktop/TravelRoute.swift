import CoreLocation
import MapKit

// Only distance belongs on a postcard. The device fix and departure coordinate are never serialized.
struct TravelRoute: Codable {
    static let radius = 6371.0088
    static let farthest = Double.pi * radius
    let kilometers: Double

    static func upper(_ band: Int) -> Double { 100 + Double(band) * (farthest - 100) / 5 }
    static func band(for distance: Double) -> Int {
        (0..<5).first { distance <= upper($0) + 1e-9 } ?? 5
    }
    var band: Int { Self.band(for: kilometers) }
    var seconds: Int {
        let t = kilometers <= 100 ? 180 + 120 * kilometers / 100 :
            300 + 600 * (kilometers - 100) / (Self.farthest - 100)
        let interval = band
        let firstSecond = interval == 0 ? 180 : 181 + 120 * interval
        return min(300 + 120 * interval, max(firstSecond, Int(ceil(t - 1e-9))))
    }
    var hint: String { String(format: "此行约 %.0f 公里 · 用时 %d:%02d", kilometers, seconds/60, seconds%60) }

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let rad = Double.pi / 180, p = a.latitude * rad, q = b.latitude * rad
        let delta = (b.longitude - a.longitude) * rad
        let east = cos(q) * sin(delta)
        let north = cos(p) * sin(q) - sin(p) * cos(q) * cos(delta)
        let dot = sin(p) * sin(q) + cos(p) * cos(q) * cos(delta)
        return radius * atan2(hypot(east, north), dot)
    }
    init?(from home: CLLocationCoordinate2D, to pin: CLLocationCoordinate2D, band: Int) {
        guard CLLocationCoordinate2DIsValid(home), CLLocationCoordinate2DIsValid(pin) else { return nil }
        kilometers = Self.distance(home, pin)
        guard self.band == band else { return nil }
    }
    static func antipode(of point: CLLocationCoordinate2D) -> CLLocationCoordinate2D {
        .init(latitude: -point.latitude, longitude: point.longitude >= 0 ? point.longitude - 180 : point.longitude + 180)
    }
    static func target(from home: CLLocationCoordinate2D, distance: Double, bearing: Double) -> CLLocationCoordinate2D {
        let rad = Double.pi/180, p = home.latitude*rad, l = home.longitude*rad
        let arc = distance/radius, course = bearing*rad
        // Rotate the unit vector along the local north/east tangent; also works at the poles.
        let along = cos(p)*cos(arc) - sin(p)*cos(course)*sin(arc)
        let east = sin(course)*sin(arc), z = sin(p)*cos(arc) + cos(p)*cos(course)*sin(arc)
        let x = cos(l)*along - sin(l)*east, y = sin(l)*along + cos(l)*east
        return .init(latitude: atan2(z,hypot(x,y))/rad, longitude: atan2(y,x)/rad)
    }
    static func randomTarget(from home: CLLocationCoordinate2D, band: Int) -> CLLocationCoordinate2D {
        let low = band == 0 ? 0 : upper(band-1)
        return target(from: home, distance: Double.random(in: low...upper(band)), bearing: Double.random(in: 0..<360))
    }
}

final class TravelBands {
    private static let key = "dutycat.travel.bands.v1"
    private let store: UserDefaults
    private var remaining: [Int]
    init(store: UserDefaults) {
        self.store = store
        let saved = store.array(forKey: Self.key) as? [Int] ?? []
        remaining = saved.allSatisfy((0..<6).contains) && Set(saved).count == saved.count ? saved : []
    }
    func next() -> Int {
        if remaining.isEmpty { remaining = Array(0..<6).shuffled(); store.set(remaining, forKey: Self.key) }
        return remaining[0]
    }
    func finish(_ band: Int, departed: Bool) {
        guard remaining.first == band else { return }
        remaining.removeFirst()
        if !departed { remaining.append(band) }
        store.set(remaining, forKey: Self.key)
    }
}

// MapKit requests have separate deadlines so an unavailable map cannot leave a trip pending forever.
@MainActor
func travelMapResult<T>(seconds: Double = 8, cancel: @escaping @MainActor @Sendable () -> Void,
                        _ lookup: () async throws -> T) async -> T? {
    guard !Task.isCancelled else { return nil }
    let timeout = DispatchWorkItem { cancel() }
    DispatchQueue.main.asyncAfter(deadline: .now()+seconds, execute: timeout)
    defer { timeout.cancel() }
    let result = try? await withTaskCancellationHandler(operation: lookup, onCancel: {
        Task { @MainActor in cancel() }
    })
    return Task.isCancelled ? nil : result
}

struct TravelCity {
    let id: String, name: String, country: String, code: String, zone: String
    let point: CLLocationCoordinate2D

    @MainActor static func lookup(at point: CLLocationCoordinate2D, cityCenter: Bool) async -> TravelCity? {
        guard CLLocationCoordinate2DIsValid(point),
              let reverse = MKReverseGeocodingRequest(location: .init(latitude: point.latitude, longitude: point.longitude)) else { return nil }
        let locale = Locale(identifier: "zh_CN")
        reverse.preferredLocale = locale
        guard let items = await travelMapResult(cancel: { reverse.cancel() }, { try await reverse.mapItems }),
              let item = items.first, let address = item.addressRepresentations,
              let name = address.cityName, !name.isEmpty, let code = address.region?.identifier else { return nil }
        var pin = point, zone = item.timeZone
        let region = address.regionName ?? locale.localizedString(forRegionCode:code) ?? code
        if cityCenter {
            let context = address.cityWithContext(.full) ?? (name + ", " + region)
            guard let forward = MKGeocodingRequest(addressString: context) else { return nil }
            forward.preferredLocale = locale
            forward.region = MKCoordinateRegion(center: point, latitudinalMeters: 150_000, longitudinalMeters: 150_000)
            guard let centers = await travelMapResult(cancel: { forward.cancel() }, { try await forward.mapItems }) else { return nil }
            let cities = centers.filter { result in
                guard result.pointOfInterestCategory == nil, let label = result.addressRepresentations,
                      label.region?.identifier == code, InkText.plain(label.cityName ?? result.name ?? "") == InkText.plain(name),
                      result.name.map(InkText.plain) == InkText.plain(name),
                      TravelRoute.distance(point,result.location.coordinate) <= 150 else { return false }
                if let a = address.cityWithContext(.full), let b = label.cityWithContext(.full) {
                    return InkText.plain(a) == InkText.plain(b)
                }
                return true
            }
            guard let match = cities.first, cities.dropFirst().allSatisfy({ candidate in
                if let id = match.identifier, candidate.identifier == id { return true }
                let a = match.location.coordinate, b = candidate.location.coordinate
                return a.latitude == b.latitude && a.longitude == b.longitude
            }) else { return nil }
            pin = match.location.coordinate;zone = match.timeZone ?? zone
        }
        return TravelCity(id:"map-\(code)-\(name)",name:name,country:region,code:code,zone:zone?.identifier ?? "UTC",point:pin)
    }
    func otherSide() -> Place {
        let pin = TravelRoute.antipode(of:point)
        let id = String(format:"antipode:%.4f,%.4f",locale:Locale(identifier:"en_US_POSIX"),pin.latitude,pin.longitude)
        let origin = PostOrigin(name:"地球另一面",kind:"坐标",latitude:pin.latitude,longitude:pin.longitude,identifiers:[id])
        return Place(id:id,city:"地球另一面",country:"",zone:"UTC",stamp:"旅行爪印",icon:"🐾",notes:[],
                     latitude:pin.latitude,longitude:pin.longitude,origin:origin,journey:TravelRoute(from:point,to:pin,band:5))
    }
}

// Core Location calls the delegate on the run loop where this manager was created.
@MainActor final class TravelCityLocator: NSObject, @preconcurrency CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var pending: CheckedContinuation<CLLocation?,Never>?
    private var timeout: DispatchWorkItem?
    private var asked = false, locating = false

    func currentCity() async -> TravelCity? {
        guard !Task.isCancelled else { return nil }
        let fix: CLLocation? = await withCheckedContinuation { continuation in
            pending = continuation
            let limit = DispatchWorkItem { [weak self] in self?.finish(nil) }
            timeout = limit
            DispatchQueue.main.asyncAfter(deadline: .now() + (manager.authorizationStatus == .notDetermined ? 30 : 15), execute: limit)
            manager.desiredAccuracy = kCLLocationAccuracyThreeKilometers;manager.delegate = self
            locationManagerDidChangeAuthorization(manager)
        }
        guard !Task.isCancelled, let fix = fix else { return nil }
        return await TravelCity.lookup(at:fix.coordinate,cityCenter:true)
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard pending != nil else { return }
        switch manager.authorizationStatus {
        case .notDetermined:
            if !asked { asked=true;manager.requestWhenInUseAuthorization() }
        case .authorizedAlways, .authorizedWhenInUse:
            guard !locating else { return };locating=true
            manager.requestLocation()
        default: finish(nil)
        }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let fix = locations.last { $0.horizontalAccuracy >= 0 && $0.horizontalAccuracy <= 25_000 &&
            abs($0.timestamp.timeIntervalSinceNow) <= 120 && CLLocationCoordinate2DIsValid($0.coordinate) }
        finish(fix)
    }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { finish(nil) }
    func cancel() { finish(nil) }
    private func finish(_ location: CLLocation?) {
        let reply=pending;pending=nil;timeout?.cancel();timeout=nil
        manager.delegate=nil;manager.stopUpdatingLocation();reply?.resume(returning:location)
    }
}
