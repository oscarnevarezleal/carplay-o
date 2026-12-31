import DashCore
import MapKit
import Observation
import UIKit

/// Owns the app's parts and connects them, so voice, search and widgets all
/// go through the same actions.
@MainActor
@Observable
final class AppModel {
    enum Sheet: String, Identifiable {
        case search, settings
        var id: String { rawValue }
    }

    let settings = SettingsStore()
    let speaker = Speaker()
    let navigation: NavigationModel
    let music = MusicModel()
    let voice = VoiceModel()

    var sheet: Sheet?

    init() {
        navigation = NavigationModel(speaker: speaker)
    }

    func start() {
        UIApplication.shared.isIdleTimerDisabled = true
        speaker.isMuted = settings.value.guidanceMuted
        navigation.start()
        voice.onListeningChange = { [speaker] in speaker.isHeldForMicrophone = $0 }
        voice.onTranscript = { [weak self] text in
            Task { await self?.handle(VoiceCommand(transcript: text)) }
        }
        #if DEBUG
        applyLaunchArguments()
        #endif
    }

    func toggleVoice() {
        if voice.isListening {
            voice.finish()
        } else {
            speaker.stop()
            Task { await voice.listen() }
        }
    }

    func navigate(to place: Place?, missing name: String) {
        guard let place else {
            say("\(name) isn't set yet. You can add it in settings when you're parked.")
            return
        }
        Task { await navigation.navigate(to: place) }
    }

    func setMuted(_ muted: Bool) {
        settings.value.guidanceMuted = muted
        speaker.isMuted = muted
    }

    private func say(_ text: String) {
        voice.message = text
        speaker.say(text, evenIfMuted: true)
    }

    private func handle(_ command: VoiceCommand) async {
        switch command {
        case .navigate(let query):
            guard let place = await PlaceSearch.first(query, near: navigation.location?.coordinate) else {
                say("I couldn't find \(query).")
                return
            }
            say("Going to \(place.name).")
            await navigation.navigate(to: place)
        case .navigateHome: navigate(to: settings.value.home, missing: "Home")
        case .navigateWork: navigate(to: settings.value.work, missing: "Work")
        case .stopNavigation:
            navigation.stop()
            say("Navigation ended.")
        case .tripStatus:
            say(navigation.spokenStatus ?? "You're not navigating right now.")
        case .play: music.play()
        case .pause: music.pause()
        case .nextTrack: music.next()
        case .previousTrack: music.previous()
        case .playSpecific:
            say("I can play, pause and skip, but I can't choose music yet.")
        case .muteGuidance: setMuted(true)
        case .unmuteGuidance:
            setMuted(false)
            say("Directions are on.")
        case .unknown(let text):
            say(text.isEmpty ? "I didn't hear anything." : "Sorry, I can't do that yet.")
        }
    }

    #if DEBUG
    /// `-demoDestination "lat,lon,Name"` starts a trip and `-openSheet settings`
    /// opens a sheet. Used for automated screenshots.
    private func applyLaunchArguments() {
        let defaults = UserDefaults.standard
        if let name = defaults.string(forKey: "openSheet") { sheet = Sheet(rawValue: name) }
        let parts = (defaults.string(forKey: "demoDestination") ?? "").split(separator: ",")
        guard parts.count == 3, let latitude = Double(parts[0]), let longitude = Double(parts[1]) else { return }
        let place = Place(name: String(parts[2]), coordinate: Coordinate(latitude: latitude, longitude: longitude))
        Task {
            for _ in 0..<60 where navigation.location == nil { try? await Task.sleep(for: .seconds(1)) }
            await navigation.navigate(to: place)
        }
    }
    #endif
}
