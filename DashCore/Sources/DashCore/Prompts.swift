import Foundation

public enum DistanceText {
    /// Rounded the way a person would say it. `spoken` uses full unit names.
    public static func string(meters: Double, metric: Bool, spoken: Bool = false) -> String {
        let meters = max(0, meters)
        if metric {
            if meters < 950 {
                let value = rounded(meters)
                return spoken ? "\(value) meters" : "\(value) m"
            }
            return large(meters / 1000, short: "km", singular: "kilometer", spoken: spoken)
        }
        let feet = meters * 3.28084
        if feet < 1000 {
            let value = rounded(feet)
            return spoken ? "\(value) feet" : "\(value) ft"
        }
        return large(meters / 1609.344, short: "mi", singular: "mile", spoken: spoken)
    }

    private static func rounded(_ value: Double) -> Int {
        let step = value < 100 ? 10.0 : 50.0
        return Int((value / step).rounded() * step)
    }

    private static func large(_ value: Double, short: String, singular: String, spoken: Bool) -> String {
        let tenths = (value * 10).rounded() / 10
        let isWhole = tenths == tenths.rounded()
        let number = value >= 10 || isWhole ? String(Int(value.rounded())) : String(format: "%.1f", tenths)
        guard spoken else { return "\(number) \(short)" }
        return number == "1" ? "1 \(singular)" : "\(number) \(singular)s"
    }
}

/// Decides when to speak, so each turn is announced once early and once close.
public struct PromptPlanner: Sendable {
    private enum Stage: Int { case none, early, close }

    private var maneuverIndex: Int?
    private var stage = Stage.none
    private var announcedArrival = false

    public init() {}

    /// - Parameter speed: meters per second; negative when unknown.
    public mutating func prompt(
        for progress: RouteProgress, route: NavigationRoute, speed: Double, metric: Bool
    ) -> String? {
        if progress.hasArrived {
            guard !announcedArrival else { return nil }
            announcedArrival = true
            return "You have arrived."
        }
        guard !progress.isOffRoute,
              let index = progress.nextManeuverIndex,
              let distance = progress.distanceToManeuver else { return nil }

        if index != maneuverIndex {
            maneuverIndex = index
            stage = .none
        }

        let speed = max(0, speed)
        let closeDistance = min(250, max(40, speed * 8))
        let earlyDistance = min(2000, max(300, speed * 35))
        let instruction = route.maneuvers[index].instruction

        if distance <= closeDistance, stage != .close {
            stage = .close
            return instruction
        }
        if distance <= earlyDistance, stage == .none {
            stage = .early
            let spokenDistance = DistanceText.string(meters: distance, metric: metric, spoken: true)
            return "In \(spokenDistance), \(instruction.lowercasingFirstWord)"
        }
        return nil
    }
}

extension String {
    /// "Turn right onto Main St" -> "turn right onto Main St"
    var lowercasingFirstWord: String { prefix(1).lowercased() + dropFirst() }
}

public enum ManeuverSymbol {
    /// MapKit gives only text for each step, so the arrow is read from the
    /// wording. Falls back to a plain arrow for anything unrecognised.
    public static func name(for instruction: String) -> String {
        let text = instruction.lowercased()
        func has(_ words: String...) -> Bool { words.contains { text.contains($0) } }

        if has("destination", "arrive") { return "mappin.circle.fill" }
        if has("u-turn", "u turn") { return "arrow.uturn.left" }
        if has("roundabout", "rotary", "traffic circle") { return "arrow.triangle.2.circlepath" }
        if has("merge") { return "arrow.merge" }
        if has("keep left", "slight left", "bear left") { return "arrow.up.left" }
        if has("keep right", "slight right", "bear right", "exit") { return "arrow.up.right" }
        if has("turn left", "sharp left", "left onto", "left turn") { return "arrow.turn.up.left" }
        if has("turn right", "sharp right", "right onto", "right turn") { return "arrow.turn.up.right" }
        return "arrow.up"
    }
}
