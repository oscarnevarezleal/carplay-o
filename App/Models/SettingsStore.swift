import DashCore
import ImageIO
import Observation
import SwiftUI
import UniformTypeIdentifiers

@MainActor
@Observable
final class SettingsStore {
    var value: DashSettings {
        didSet {
            guard value != oldValue, let data = try? JSONEncoder().encode(value) else { return }
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
    private(set) var photo: UIImage?

    private static let key = "dashSettings"
    private static var photoURL: URL { URL.applicationSupportDirectory.appending(path: "background.jpg") }

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        value = data.flatMap { try? JSONDecoder().decode(DashSettings.self, from: $0) } ?? DashSettings()
        photo = UIImage(contentsOfFile: Self.photoURL.path)
    }

    /// Saves a screen-sized copy, so a huge photo doesn't use memory all drive.
    func setPhoto(_ data: Data) throws {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2800,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              let jpeg = UIImage(cgImage: image).jpegData(compressionQuality: 0.85)
        else { throw CocoaError(.fileReadCorruptFile) }

        try FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        try jpeg.write(to: Self.photoURL, options: .atomic)
        photo = UIImage(cgImage: image)
        value.background = .photo
    }
}

struct BackgroundPreset: Identifiable {
    let id: String
    let name: String
    let colors: [Color]

    static let all = [
        BackgroundPreset(id: "midnight", name: "Midnight", colors: [Color(red: 0.05, green: 0.08, blue: 0.2), .black]),
        BackgroundPreset(id: "sunset", name: "Sunset", colors: [Color(red: 0.95, green: 0.45, blue: 0.25), Color(red: 0.35, green: 0.1, blue: 0.4)]),
        BackgroundPreset(id: "ocean", name: "Ocean", colors: [Color(red: 0.1, green: 0.55, blue: 0.7), Color(red: 0.02, green: 0.15, blue: 0.35)]),
        BackgroundPreset(id: "forest", name: "Forest", colors: [Color(red: 0.2, green: 0.5, blue: 0.35), Color(red: 0.03, green: 0.15, blue: 0.12)]),
        BackgroundPreset(id: "graphite", name: "Graphite", colors: [Color(white: 0.35), Color(white: 0.1)]),
        BackgroundPreset(id: "black", name: "Black", colors: [.black, .black]),
    ]

    static func named(_ id: String) -> BackgroundPreset { all.first { $0.id == id } ?? all[0] }

    var gradient: LinearGradient {
        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}
