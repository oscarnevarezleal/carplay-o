import Foundation

public enum VoiceCommand: Equatable, Sendable {
    case navigate(query: String)
    case navigateHome
    case navigateWork
    case stopNavigation
    case tripStatus
    case play
    case pause
    case nextTrack
    case previousTrack
    /// "Play some jazz": understood, but choosing music isn't supported yet.
    case playSpecific(query: String)
    case muteGuidance
    case unmuteGuidance
    case unknown(String)

    public init(transcript: String) {
        let text = transcript.lowercased()
            .replacingOccurrences(of: "’", with: "'")
            .components(separatedBy: CharacterSet(charactersIn: ".,!?")).joined()
            .split(separator: " ").joined(separator: " ")
            .removing(prefixes: ["hey dash ", "okay dash ", "can you ", "could you ", "please "])
            .removing(suffixes: [" please"])

        switch text {
        case "stop navigation", "stop navigating", "end navigation", "cancel navigation",
             "end route", "cancel route", "stop route", "end trip", "stop directions":
            self = .stopNavigation
        case "play", "play music", "resume", "resume music", "start music":
            self = .play
        case "pause", "pause music", "stop", "stop music", "stop the music", "pause the music":
            self = .pause
        case "next", "skip", "next song", "next track", "skip song", "skip this song":
            self = .nextTrack
        case "previous", "previous song", "previous track", "last song":
            self = .previousTrack
        case "mute", "mute directions", "mute navigation", "mute guidance":
            self = .muteGuidance
        case "unmute", "unmute directions", "unmute navigation", "unmute guidance":
            self = .unmuteGuidance
        case "eta", "what's my eta", "how long", "how much longer", "how far",
             "when will i arrive", "when do we arrive", "how long until we get there":
            self = .tripStatus
        case "home", "go home", "take me home", "navigate home", "drive home":
            self = .navigateHome
        case "work", "go to work", "take me to work", "navigate to work", "drive to work":
            self = .navigateWork
        default:
            let prefixes = ["navigate to ", "take me to ", "directions to ", "get directions to ",
                            "drive to ", "drive me to ", "go to ", "find "]
            if let prefix = prefixes.first(where: text.hasPrefix) {
                let query = String(text.dropFirst(prefix.count))
                self = query == "home" ? .navigateHome : .navigate(query: query)
            } else if text.hasPrefix("play ") {
                self = .playSpecific(query: String(text.dropFirst(5)))
            } else {
                self = .unknown(transcript)
            }
        }
    }
}

private extension String {
    func removing(prefixes: [String]) -> String {
        var result = self
        while let prefix = prefixes.first(where: result.hasPrefix) {
            result = String(result.dropFirst(prefix.count))
        }
        return result
    }

    func removing(suffixes: [String]) -> String {
        guard let suffix = suffixes.first(where: hasSuffix) else { return self }
        return String(dropLast(suffix.count))
    }
}
