import Foundation

public struct RouteStep: Hashable, Sendable {
    public var instruction: String
    public var path: [Coordinate]

    public init(instruction: String, path: [Coordinate]) {
        self.instruction = instruction
        self.path = path
    }
}

public struct Maneuver: Hashable, Sendable {
    public let instruction: String
    /// Meters from the start of the route to the point where it happens.
    public let distanceAlongRoute: Double
}

public struct NavigationRoute: Sendable {
    /// Where on a step's path its instruction applies.
    public enum ManeuverPosition: Sendable { case stepStart, stepEnd }

    public let path: [Coordinate]
    /// Distance from the start of the route to each point in `path`.
    let cumulative: [Double]
    public let maneuvers: [Maneuver]
    public let expectedTravelTime: TimeInterval
    public var length: Double { cumulative.last ?? 0 }

    /// Returns nil when the steps don't describe a line to follow.
    public init?(steps: [RouteStep], expectedTravelTime: TimeInterval, maneuverPosition: ManeuverPosition) {
        var path: [Coordinate] = []
        var cumulative: [Double] = []
        var maneuvers: [Maneuver] = []

        for step in steps {
            let start = cumulative.last ?? 0
            for point in step.path {
                guard let last = path.last else {
                    path.append(point)
                    cumulative.append(0)
                    continue
                }
                guard point != last else { continue }
                cumulative.append((cumulative.last ?? 0) + last.distance(to: point))
                path.append(point)
            }
            let instruction = step.instruction.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !instruction.isEmpty else { continue }
            let position = maneuverPosition == .stepStart ? start : (cumulative.last ?? 0)
            maneuvers.append(Maneuver(instruction: instruction, distanceAlongRoute: position))
        }

        guard path.count >= 2 else { return nil }
        self.path = path
        self.cumulative = cumulative
        self.maneuvers = maneuvers
        self.expectedTravelTime = expectedTravelTime
    }
}

public struct RouteProgress: Equatable, Sendable {
    public var distanceTraveled: Double
    public var distanceRemaining: Double
    public var timeRemaining: TimeInterval
    /// Index into `NavigationRoute.maneuvers`; nil once all are behind us.
    public var nextManeuverIndex: Int?
    public var distanceToManeuver: Double?
    /// Direction of the road at the current position.
    public var roadBearing: Double
    public var isOffRoute: Bool
    public var hasArrived: Bool
}

/// Turns a stream of GPS fixes into progress along a route.
public struct RouteTracker: Sendable {
    public let route: NavigationRoute
    public private(set) var progress: RouteProgress?

    private var missedFixes = 0
    private var hasArrived = false

    static let offRouteDistance = 40.0
    static let missedFixesBeforeOffRoute = 3
    static let arrivalDistance = 30.0
    static let worstUsableAccuracy = 100.0

    public init(route: NavigationRoute) { self.route = route }

    @discardableResult
    public mutating func update(location: Coordinate, accuracy: Double) -> RouteProgress? {
        guard accuracy >= 0, accuracy <= Self.worstUsableAccuracy else { return progress }

        let tolerance = Self.offRouteDistance + accuracy
        let traveled = progress?.distanceTraveled ?? 0
        // Look near the last position first, so a route that crosses or
        // doubles back on itself doesn't make progress jump.
        var match = nearestPoint(to: location, within: (traveled - 50)...(traveled + 500))
        if match == nil || match!.offset > tolerance {
            match = nearestPoint(to: location, within: 0...route.length)
        }
        guard let match else { return progress }

        if match.offset > tolerance {
            missedFixes += 1
            // Keep the last trusted position until the car is back on a route.
            if var stale = progress ?? makeProgress(at: 0, bearing: match.bearing) as RouteProgress? {
                stale.isOffRoute = missedFixes >= Self.missedFixesBeforeOffRoute
                progress = stale
            }
            return progress
        }

        missedFixes = 0
        progress = makeProgress(at: match.along, bearing: match.bearing)
        return progress
    }

    private mutating func makeProgress(at along: Double, bearing: Double) -> RouteProgress {
        let remaining = max(0, route.length - along)
        if remaining <= Self.arrivalDistance { hasArrived = true }
        // A few meters of slack so a turn being made isn't shown as upcoming.
        let next = route.maneuvers.firstIndex { $0.distanceAlongRoute > along + 5 }
        return RouteProgress(
            distanceTraveled: along,
            distanceRemaining: remaining,
            timeRemaining: route.length > 0 ? route.expectedTravelTime * remaining / route.length : 0,
            nextManeuverIndex: next,
            distanceToManeuver: next.map { route.maneuvers[$0].distanceAlongRoute - along },
            roadBearing: bearing,
            isOffRoute: false,
            hasArrived: hasArrived
        )
    }

    private func nearestPoint(
        to location: Coordinate, within range: ClosedRange<Double>
    ) -> (along: Double, offset: Double, bearing: Double)? {
        var best: (along: Double, offset: Double, bearing: Double)?
        for index in 0..<(route.path.count - 1) {
            let startDistance = route.cumulative[index]
            let endDistance = route.cumulative[index + 1]
            if endDistance < range.lowerBound { continue }
            if startDistance > range.upperBound { break }

            let start = route.path[index]
            let end = route.path[index + 1]
            let segment = end.offset(from: start)
            let point = location.offset(from: start)
            let lengthSquared = segment.east * segment.east + segment.north * segment.north
            guard lengthSquared > 0 else { continue }
            let projected = (point.east * segment.east + point.north * segment.north) / lengthSquared
            let fraction = min(1, max(0, projected))
            let offset = hypot(point.east - fraction * segment.east, point.north - fraction * segment.north)
            if best == nil || offset < best!.offset {
                best = (startDistance + fraction * (endDistance - startDistance), offset, start.bearing(to: end))
            }
        }
        return best
    }
}
