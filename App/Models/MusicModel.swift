import MediaPlayer
import Observation
import UIKit

/// Controls whatever is playing in Apple's Music app.
@MainActor
@Observable
final class MusicModel {
    enum Access { case notAsked, allowed, denied }

    private(set) var access: Access = .notAsked
    private(set) var title: String?
    private(set) var artist: String?
    private(set) var artwork: UIImage?
    private(set) var isPlaying = false

    #if targetEnvironment(simulator)
    // The simulator has no Music app, so this shows a stand-in track.
    init() {
        access = .allowed
        title = "Sample Track"
        artist = "Simulator"
    }
    func connect() {}
    func play() { isPlaying = true }
    func pause() { isPlaying = false }
    func next() {}
    func previous() {}
    #else
    @ObservationIgnored private lazy var player = MPMusicPlayerController.systemMusicPlayer
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init() {
        switch MPMediaLibrary.authorizationStatus() {
        case .authorized: begin()
        case .notDetermined: access = .notAsked
        default: access = .denied
        }
    }

    func connect() {
        Task {
            if await MPMediaLibrary.requestAuthorization() == .authorized { begin() } else { access = .denied }
        }
    }

    func play() { whenAllowed { player.play() } }
    func pause() { whenAllowed { player.pause() } }
    func next() { whenAllowed { player.skipToNextItem() } }
    func previous() {
        whenAllowed {
            if player.currentPlaybackTime > 3 { player.skipToBeginning() } else { player.skipToPreviousItem() }
        }
    }

    private func whenAllowed(_ action: () -> Void) {
        if access == .allowed { action() } else if access == .notAsked { connect() }
    }

    private func begin() {
        access = .allowed
        guard observers.isEmpty else { return }
        let names: [Notification.Name] = [
            .MPMusicPlayerControllerNowPlayingItemDidChange, .MPMusicPlayerControllerPlaybackStateDidChange,
            UIApplication.didBecomeActiveNotification,
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
        player.beginGeneratingPlaybackNotifications()
        refresh()
    }

    private func refresh() {
        let item = player.nowPlayingItem
        title = item?.title
        artist = item?.artist
        artwork = item?.artwork?.image(at: CGSize(width: 200, height: 200))
        isPlaying = player.playbackState == .playing
    }
    #endif
}
