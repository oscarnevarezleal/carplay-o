import CoreLocation
import DashCore
import MapKit
import Observation

@MainActor
@Observable
final class NavigationModel: NSObject, CLLocationManagerDelegate {
    private(set) var location: CLLocation?
    private(set) var heading: Double?
    private(set) var isLocationDenied = false
    private(set) var destination: Place?
    private(set) var route: NavigationRoute?
    private(set) var progress: RouteProgress?
    private(set) var isRouting = false
    private(set) var errorMessage: String?

    var isNavigating: Bool { destination != nil }
    /// Meters per second, or nil without a good reading.
    var speed: Double? { location.flatMap { $0.speed >= 0 ? $0.speed : nil } }
    /// About 10 km/h: used to lock typing and setup while driving.
    var isMoving: Bool { (speed ?? 0) > 3 }
    var usesMetric: Bool { Locale.current.measurementSystem == .metric }

    var nextManeuver: Maneuver? {
        guard let route, let index = progress?.nextManeuverIndex else { return nil }
        return route.maneuvers[index]
    }

    var spokenStatus: String? {
        guard let destination, let progress else { return nil }
        let minutes = max(1, Int((progress.timeRemaining / 60).rounded()))
        let time = Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .wide))
        let distance = DistanceText.string(meters: progress.distanceRemaining, metric: usesMetric, spoken: true)
        return "\(time) to \(destination.name), \(distance) to go."
    }

    @ObservationIgnored private let manager = CLLocationManager()
    @ObservationIgnored private let speaker: Speaker
    @ObservationIgnored private var tracker: RouteTracker?
    @ObservationIgnored private var planner = PromptPlanner()
    @ObservationIgnored private var lastRouteRequest = Date.distantPast
    @ObservationIgnored private var requestID = 0

    init(speaker: Speaker) {
        self.speaker = speaker
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.activityType = .automotiveNavigation
        manager.pausesLocationUpdatesAutomatically = false
        manager.headingOrientation = .landscapeLeft
    }

    func start() {
        if manager.authorizationStatus == .notDetermined { manager.requestWhenInUseAuthorization() }
        manager.startUpdatingLocation()
        manager.startUpdatingHeading()
    }

    // MARK: Trip

    func navigate(to place: Place) async {
        stop()
        destination = place
        // Keeps directions going if a call or another app comes up.
        manager.allowsBackgroundLocationUpdates = true
        await loadRoute()
    }

    func retry() async { await loadRoute() }

    func stop() {
        requestID += 1
        destination = nil
        route = nil
        progress = nil
        tracker = nil
        errorMessage = nil
        isRouting = false
        manager.allowsBackgroundLocationUpdates = false
        speaker.stop()
    }

    private func loadRoute() async {
        guard let destination else { return }
        guard let location else {
            errorMessage = "Waiting for your location."
            return
        }
        requestID += 1
        let id = requestID
        lastRouteRequest = .now
        isRouting = true
        errorMessage = nil

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: location.coordinate))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate.clLocation))
        request.transportType = .automobile

        var found: NavigationRoute?
        var message = "No driving route found."
        do {
            found = try await MKDirections(request: request).calculate().routes.first.flatMap(Self.convert)
        } catch {
            message = "Couldn't get directions."
        }
        // A newer request or "stop" replaced this one while it was loading.
        guard id == requestID else { return }
        isRouting = false
        guard let found else {
            errorMessage = message
            return
        }
        route = found
        tracker = RouteTracker(route: found)
        planner = PromptPlanner()
        advance(with: self.location ?? location)
    }

    private static func convert(_ route: MKRoute) -> NavigationRoute? {
        let steps = route.steps.map { step in
            RouteStep(instruction: step.instructions, path: step.polyline.coordinates.map(Coordinate.init))
        }
        return NavigationRoute(steps: steps, expectedTravelTime: route.expectedTravelTime, maneuverPosition: .stepStart)
    }

    private func advance(with location: CLLocation) {
        if destination != nil, route == nil, !isRouting, canRequestRoute { Task { await loadRoute() } }
        guard let route, tracker != nil else { return }
        progress = tracker?.update(location: Coordinate(location.coordinate), accuracy: location.horizontalAccuracy)
        guard let progress else { return }

        if let prompt = planner.prompt(for: progress, route: route, speed: location.speed, metric: usesMetric) {
            speaker.say(prompt)
        }
        if progress.hasArrived {
            // Not stop(): that would cut off "You have arrived".
            destination = nil
            self.route = nil
            self.progress = nil
            tracker = nil
            manager.allowsBackgroundLocationUpdates = false
        } else if progress.isOffRoute, !isRouting, canRequestRoute {
            Task { await loadRoute() }
        }
    }

    /// Apple limits how often apps may ask for directions.
    private var canRequestRoute: Bool { Date.now.timeIntervalSince(lastRouteRequest) > 15 }

    // MARK: Location. Core Location calls these on the main thread, where the manager was made.

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let latest = locations.last else { return }
        MainActor.assumeIsolated {
            location = latest
            advance(with: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let degrees = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        MainActor.assumeIsolated { heading = degrees }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        MainActor.assumeIsolated { isLocationDenied = status == .denied || status == .restricted }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

extension MKPolyline {
    var coordinates: [CLLocationCoordinate2D] {
        var result = [CLLocationCoordinate2D](repeating: kCLLocationCoordinate2DInvalid, count: pointCount)
        getCoordinates(&result, range: NSRange(location: 0, length: pointCount))
        return result
    }
}
