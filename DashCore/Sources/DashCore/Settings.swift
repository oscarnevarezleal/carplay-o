import Foundation

public enum WidgetKind: String, Codable, CaseIterable, Sendable {
    case trip, music, speed, clock, places, compass
}

public struct WidgetItem: Hashable, Codable, Identifiable, Sendable {
    public var kind: WidgetKind
    public var isWide: Bool
    public var isVisible: Bool
    public var id: WidgetKind { kind }

    public init(_ kind: WidgetKind, isWide: Bool = false, isVisible: Bool = true) {
        self.kind = kind
        self.isWide = isWide
        self.isVisible = isVisible
    }
}

public enum Background: Hashable, Codable, Sendable {
    case preset(String)
    /// The person's own photo, stored separately as a file.
    case photo
}

public enum MapLook: String, Codable, CaseIterable, Sendable {
    case dark, light, satellite
}

public struct Place: Hashable, Codable, Sendable {
    public var name: String
    public var coordinate: Coordinate

    public init(name: String, coordinate: Coordinate) {
        self.name = name
        self.coordinate = coordinate
    }
}

public struct DashSettings: Hashable, Codable, Sendable {
    public var widgets: [WidgetItem] = Self.defaultWidgets
    public var background: Background = .preset("midnight")
    /// How much to darken the background so text stays readable, 0...0.8.
    public var dimming: Double = 0.15
    public var mapLook: MapLook = .dark
    public var mapOnRight = false
    public var guidanceMuted = false
    public var home: Place?
    public var work: Place?

    public static let defaultWidgets: [WidgetItem] = [
        WidgetItem(.trip, isWide: true), WidgetItem(.music, isWide: true),
        WidgetItem(.speed), WidgetItem(.clock),
        WidgetItem(.places, isWide: true), WidgetItem(.compass, isVisible: false),
    ]

    public init() {}

    /// Decodes field by field, so settings saved by another version of the app
    /// lose only what can't be read instead of resetting everything.
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ fallback: T) -> T {
            (try? values.decodeIfPresent(T.self, forKey: key)) ?? fallback
        }
        let saved = read(.widgets, [Lossy<WidgetItem>]()).compactMap(\.value)
        widgets = Self.completed(saved)
        background = read(.background, .preset("midnight"))
        dimming = min(0.8, max(0, read(.dimming, 0.15)))
        mapLook = read(.mapLook, .dark)
        mapOnRight = read(.mapOnRight, false)
        guidanceMuted = read(.guidanceMuted, false)
        home = try? values.decodeIfPresent(Place.self, forKey: .home)
        work = try? values.decodeIfPresent(Place.self, forKey: .work)
    }

    /// Every kind exactly once: saved order first, then kinds added since.
    static func completed(_ saved: [WidgetItem]) -> [WidgetItem] {
        guard !saved.isEmpty else { return defaultWidgets }
        var seen = Set<WidgetKind>()
        var result = saved.filter { seen.insert($0.kind).inserted }
        for item in defaultWidgets where !seen.contains(item.kind) {
            var added = item
            added.isVisible = false
            result.append(added)
        }
        return result
    }

    /// Visible widgets packed into rows of two columns, keeping their order.
    public var widgetRows: [[WidgetItem]] {
        var rows: [[WidgetItem]] = []
        var openRow = false
        for item in widgets where item.isVisible {
            if !item.isWide, openRow {
                rows[rows.count - 1].append(item)
                openRow = false
            } else {
                rows.append([item])
                openRow = !item.isWide
            }
        }
        return rows
    }
}

private struct Lossy<Value: Decodable>: Decodable {
    let value: Value?
    init(from decoder: Decoder) throws { value = try? Value(from: decoder) }
}
