import Foundation

public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    static let metersPerDegree = 6_371_000.0 * .pi / 180

    /// Offset from `origin` in meters on a local flat plane. Accurate enough
    /// for the short distances between neighbouring route points.
    func offset(from origin: Coordinate) -> (east: Double, north: Double) {
        var deltaLongitude = longitude - origin.longitude
        if deltaLongitude > 180 { deltaLongitude -= 360 }
        if deltaLongitude < -180 { deltaLongitude += 360 }
        let scale = cos((latitude + origin.latitude) / 2 * .pi / 180)
        return (deltaLongitude * scale * Self.metersPerDegree,
                (latitude - origin.latitude) * Self.metersPerDegree)
    }

    public func distance(to other: Coordinate) -> Double {
        let delta = other.offset(from: self)
        return hypot(delta.east, delta.north)
    }

    /// Compass bearing in degrees, 0..<360.
    public func bearing(to other: Coordinate) -> Double {
        let delta = other.offset(from: self)
        let degrees = atan2(delta.east, delta.north) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }
}
