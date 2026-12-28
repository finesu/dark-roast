import AudioToolbox
import Foundation

/// What the app can play. The raw value is the name of the file.
enum Sound: String, CaseIterable {
    case start = "steam-start"
    case stop = "steam-stop"
}

/// Plays the sounds as system sounds, because those follow "Play user interface sound effects" in
/// System Settings > Sound by themselves. So the app needs no switch of its own.
@MainActor
final class SoundPlayer {
    /// Loaded once, at launch, so the first click doesn't wait for the files. A sound that can't be loaded is missing here
    /// and stays silent: the app works without it.
    let sounds: [Sound: SystemSoundID]

    init(bundle: Bundle = .main) {
        var sounds: [Sound: SystemSoundID] = [:]
        for sound in Sound.allCases {
            guard let file = bundle.url(forResource: sound.rawValue, withExtension: "wav") else { continue }
            var id: SystemSoundID = 0
            if AudioServicesCreateSystemSoundID(file as CFURL, &id) == kAudioServicesNoError { sounds[sound] = id }
        }
        self.sounds = sounds
    }

    /// Returns at once, the sound plays by itself.
    func play(_ sound: Sound) {
        if let id = sounds[sound] { AudioServicesPlaySystemSoundWithCompletion(id, nil) }
    }
}
