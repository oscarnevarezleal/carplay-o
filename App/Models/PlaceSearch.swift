import DashCore
import MapKit

extension Coordinate {
    init(_ coordinate: CLLocationCoordinate2D) {
        self.init(latitude: coordinate.latitude, longitude: coordinate.longitude)
    }
    var clLocation: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }
}

struct FoundPlace: Identifiable {
    let id = UUID()
    let place: Place
    let address: String
}

enum PlaceSearch {
    static func places(_ query: String, near center: CLLocationCoordinate2D?) async throws -> [FoundPlace] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let center {
            request.region = MKCoordinateRegion(center: center, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        return try await MKLocalSearch(request: request).start().mapItems.map { item in
            FoundPlace(
                place: Place(name: item.name ?? query, coordinate: Coordinate(item.placemark.coordinate)),
                address: item.placemark.title ?? "")
        }
    }

    static func first(_ query: String, near center: CLLocationCoordinate2D?) async -> Place? {
        try? await places(query, near: center).first?.place
    }
}
