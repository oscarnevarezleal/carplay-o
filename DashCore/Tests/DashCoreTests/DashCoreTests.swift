import XCTest
@testable import DashCore

/// Points measured in meters east/north of a fixed origin.
private func at(_ east: Double, _ north: Double) -> Coordinate {
    let latitude = 40.0 + north / Coordinate.metersPerDegree
    let scale = cos((latitude + 40) / 2 * .pi / 180)
    return Coordinate(latitude: latitude, longitude: -100 + east / (Coordinate.metersPerDegree * scale))
}

/// 1 km north, right turn, 1 km east.
private func makeRoute(_ position: NavigationRoute.ManeuverPosition = .stepStart) -> NavigationRoute {
    NavigationRoute(steps: [
        RouteStep(instruction: "", path: [at(0, 0), at(0, 1000)]),
        RouteStep(instruction: "Turn right onto Main St", path: [at(0, 1000), at(1000, 1000)]),
        RouteStep(instruction: "The destination is on your left", path: [at(1000, 1000)]),
    ], expectedTravelTime: 200, maneuverPosition: position)!
}

final class RouteTrackerTests: XCTestCase {
    func testGeometry() {
        XCTAssertEqual(at(0, 0).distance(to: at(300, 400)), 500, accuracy: 0.5)
        XCTAssertEqual(at(0, 0).bearing(to: at(100, 0)), 90, accuracy: 0.1)
        XCTAssertEqual(at(0, 0).bearing(to: at(-100, 0)), 270, accuracy: 0.1)
        let west = Coordinate(latitude: 0, longitude: 179.999)
        XCTAssertLessThan(west.distance(to: Coordinate(latitude: 0, longitude: -179.999)), 300)
    }

    func testManeuverPositions() {
        XCTAssertEqual(makeRoute(.stepStart).maneuvers[0].distanceAlongRoute, 1000, accuracy: 1)
        XCTAssertEqual(makeRoute(.stepEnd).maneuvers[0].distanceAlongRoute, 2000, accuracy: 1)
    }

    func testRejectsEmptyRoute() {
        XCTAssertNil(NavigationRoute(steps: [], expectedTravelTime: 0, maneuverPosition: .stepStart))
    }

    func testProgressAlongRoute() throws {
        var tracker = RouteTracker(route: makeRoute())
        let first = try XCTUnwrap(tracker.update(location: at(5, 400), accuracy: 5))
        XCTAssertEqual(first.nextManeuverIndex, 0)
        XCTAssertEqual(try XCTUnwrap(first.distanceToManeuver), 600, accuracy: 2)
        XCTAssertEqual(first.timeRemaining, 160, accuracy: 1)
        XCTAssertEqual(first.roadBearing, 0, accuracy: 0.5)

        let second = try XCTUnwrap(tracker.update(location: at(200, 1000), accuracy: 5))
        XCTAssertEqual(second.nextManeuverIndex, 1)
        XCTAssertEqual(second.distanceRemaining, 800, accuracy: 2)
    }

    func testOffRouteNeedsSeveralFixesAndRecovers() {
        var tracker = RouteTracker(route: makeRoute())
        tracker.update(location: at(0, 300), accuracy: 5)
        XCTAssertEqual(tracker.update(location: at(-200, 300), accuracy: 5)?.isOffRoute, false)
        XCTAssertEqual(tracker.update(location: at(-210, 300), accuracy: 5)?.isOffRoute, false)
        XCTAssertEqual(tracker.update(location: at(-220, 300), accuracy: 5)?.isOffRoute, true)
        XCTAssertEqual(tracker.update(location: at(0, 350), accuracy: 5)?.isOffRoute, false)
    }

    func testIgnoresUnusableFix() {
        var tracker = RouteTracker(route: makeRoute())
        tracker.update(location: at(0, 300), accuracy: 5)
        let before = tracker.progress
        XCTAssertEqual(tracker.update(location: at(0, 900), accuracy: 500), before)
        XCTAssertEqual(tracker.update(location: at(0, 900), accuracy: -1), before)
    }

    func testDoublingBackDoesNotJumpAhead() {
        let route = NavigationRoute(steps: [
            RouteStep(instruction: "Go", path: [at(0, 0), at(0, 3000)]),
            RouteStep(instruction: "Make a U-turn", path: [at(0, 3000), at(10, 3000), at(10, 0)]),
        ], expectedTravelTime: 100, maneuverPosition: .stepStart)!
        var tracker = RouteTracker(route: route)
        tracker.update(location: at(0, 100), accuracy: 5)
        // Drifts closer to the return lane, but is still outbound.
        let progress = tracker.update(location: at(9, 200), accuracy: 5)
        XCTAssertEqual(progress?.distanceTraveled ?? 0, 200, accuracy: 2)
    }

    func testArrival() {
        var tracker = RouteTracker(route: makeRoute())
        for east in stride(from: 0.0, through: 960, by: 100) {
            XCTAssertEqual(tracker.update(location: at(east, 1000), accuracy: 5)?.hasArrived, false)
        }
        XCTAssertEqual(tracker.update(location: at(980, 1000), accuracy: 5)?.hasArrived, true)
    }
}

final class PromptTests: XCTestCase {
    func testWholeDriveSpeaksEachPromptOnce() {
        let route = makeRoute()
        var tracker = RouteTracker(route: route)
        var planner = PromptPlanner()
        var spoken: [String] = []
        let drive = stride(from: 0.0, through: 1000, by: 10).map { at(0, $0) }
            + stride(from: 10.0, through: 1000, by: 10).map { at($0, 1000) }
        for point in drive {
            let progress = tracker.update(location: point, accuracy: 5)!
            if let text = planner.prompt(for: progress, route: route, speed: 10, metric: true) {
                spoken.append(text)
            }
        }
        XCTAssertEqual(spoken, [
            "In 350 meters, turn right onto Main St",
            "Turn right onto Main St",
            "In 350 meters, the destination is on your left",
            "The destination is on your left",
            "You have arrived.",
        ])
    }

    func testDistanceText() {
        XCTAssertEqual(DistanceText.string(meters: 42, metric: true), "40 m")
        XCTAssertEqual(DistanceText.string(meters: 960, metric: true), "1 km")
        XCTAssertEqual(DistanceText.string(meters: 1000, metric: true, spoken: true), "1 kilometer")
        XCTAssertEqual(DistanceText.string(meters: 2540, metric: true), "2.5 km")
        XCTAssertEqual(DistanceText.string(meters: 23_400, metric: true), "23 km")
        XCTAssertEqual(DistanceText.string(meters: 100, metric: false), "350 ft")
        XCTAssertEqual(DistanceText.string(meters: 1609.344, metric: false, spoken: true), "1 mile")
    }

    func testSymbols() {
        XCTAssertEqual(ManeuverSymbol.name(for: "Turn left onto Oak Ave"), "arrow.turn.up.left")
        XCTAssertEqual(ManeuverSymbol.name(for: "Keep right at the fork"), "arrow.up.right")
        XCTAssertEqual(ManeuverSymbol.name(for: "The destination is on your right"), "mappin.circle.fill")
        XCTAssertEqual(ManeuverSymbol.name(for: "Continue on Main St"), "arrow.up")
    }
}

final class VoiceCommandTests: XCTestCase {
    func testCommands() {
        let cases: [(String, VoiceCommand)] = [
            ("Navigate to Central Park.", .navigate(query: "central park")),
            ("Hey Dash, take me home please", .navigateHome),
            ("Navigate to home", .navigateHome),
            ("Go to work", .navigateWork),
            ("Go to Work Cafe", .navigate(query: "work cafe")),
            ("Stop", .pause),
            ("Stop navigation", .stopNavigation),
            ("Next song", .nextTrack),
            ("Play", .play),
            ("Play some jazz", .playSpecific(query: "some jazz")),
            ("What’s my ETA?", .tripStatus),
            ("Mute directions", .muteGuidance),
            ("Banana", .unknown("Banana")),
        ]
        for (text, expected) in cases {
            XCTAssertEqual(VoiceCommand(transcript: text), expected, text)
        }
    }
}

final class SettingsTests: XCTestCase {
    func testRoundTrip() throws {
        var settings = DashSettings()
        settings.background = .photo
        settings.home = Place(name: "Home", coordinate: at(0, 0))
        settings.widgets.swapAt(0, 3)
        let data = try JSONEncoder().encode(settings)
        XCTAssertEqual(try JSONDecoder().decode(DashSettings.self, from: data), settings)
    }

    func testKeepsReadableFieldsFromOtherVersions() throws {
        let json = """
        {"widgets":[{"kind":"hologram","isWide":true,"isVisible":true},
                    {"kind":"clock","isWide":true,"isVisible":true}],
         "mapLook":"neon","mapOnRight":true,"dimming":9}
        """
        let settings = try JSONDecoder().decode(DashSettings.self, from: Data(json.utf8))
        XCTAssertEqual(settings.widgets.first, WidgetItem(.clock, isWide: true))
        XCTAssertEqual(Set(settings.widgets.map(\.kind)), Set(WidgetKind.allCases))
        XCTAssertEqual(settings.widgetRows.count, 1)
        XCTAssertEqual(settings.mapLook, .dark)
        XCTAssertTrue(settings.mapOnRight)
        XCTAssertEqual(settings.dimming, 0.8)
    }

    func testRowsKeepOrder() {
        var settings = DashSettings()
        settings.widgets = [WidgetItem(.clock), WidgetItem(.trip, isWide: true), WidgetItem(.speed), WidgetItem(.compass)]
        XCTAssertEqual(settings.widgetRows.map { $0.map(\.kind) }, [[.clock], [.trip], [.speed, .compass]])
    }
}
