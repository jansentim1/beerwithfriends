import AVFoundation
import Foundation

/// The pour you hear (Tim, 2026-12-19: "geluid bij inschenken"): 2.4 s of a
/// real beer filling a glass to the brim (Freesound 390157, CC0; cut, ranked
/// and chosen as described in tools/sound/README.md; Tim picked it on
/// 2026-12-23), played the moment the disc pours. Its length matches
/// `DrinkHeroView.pourDuration` plus the settle.
///
/// Ambient category: it respects the silent switch and never ducks whatever is
/// playing, which is what a sound in a bar app has to do. Failures are silent
/// by design: a missing file or a session the system refuses cost nothing.
enum PourSound {
    private static var player: AVAudioPlayer? = {
        guard let url = Bundle.main.url(forResource: "pour", withExtension: "wav") else {
            // Debugging aid for device logs: the resource did not make the bundle.
            print("pour.wav missing")
            return nil
        }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        let player = try? AVAudioPlayer(contentsOf: url)
        if player == nil { print("pour.wav found but AVAudioPlayer could not open it") }
        player?.volume = 0.8
        player?.prepareToPlay()
        return player
    }()

    /// Ready the player ahead of the first tap, so the first pour is not late.
    static func prepare() {
        _ = player
    }

    static func play() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
        player.currentTime = 0
        player.play()
    }
}
