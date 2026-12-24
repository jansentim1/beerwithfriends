import AVFoundation
import BeerKit
import Foundation

/// The pour you hear (Tim, 2026-12-19: "geluid bij inschenken"), one per
/// family since 2026-12-23 (Tim: "great for beer, what about the rest?"):
/// `pour-beer.wav`, `pour-wine.wav`, `pour-spirits.wav`, `pour-cocktails.wav`,
/// `pour-shots.wav`, each 2.8 s (the shot 2.4 s): `DrinkHeroView.pourDuration(for:)`
/// (2.2 s, shot 1.7 s) plus a tail that runs on under the camera (Tim,
/// 2026-12-24: "het schenkgeluid mag doorgaan als camera al open is"; 2.4 s,
/// then 3.4 s before; 2.8 s since 2026-12-24). All are cuts of CC0 Freesound recordings, ranked by a
/// local audio-text model and picked by Tim (tools/sound/README.md). A family
/// without its own file falls back to the beer, and `pour.wav` is the beer.
///
/// Ambient category: it respects the silent switch and never ducks whatever is
/// playing, which is what a sound in a bar app has to do. Failures are silent
/// by design: a missing file or a session the system refuses cost nothing.
enum PourSound {
    private static var players: [String: AVAudioPlayer] = [:]
    private static var sessionReady = false

    /// `pour-<drink id>.wav` when a drink has its own (whisky over ice, since
    /// 2026-12-23: Tim, "kunnen we ijsklontjes geluid bij de whisky doen?"),
    /// else `pour-<family>.wav`, else the beer.
    private static func player(for drink: Drink) -> AVAudioPlayer? {
        let name = Bundle.main.url(forResource: "pour-\(drink.id)", withExtension: "wav") != nil
            ? "pour-\(drink.id)" : "pour-\(drink.family.rawValue)"
        if let cached = players[name] { return cached }
        if !sessionReady {
            try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            sessionReady = true
        }
        let url = Bundle.main.url(forResource: name, withExtension: "wav")
            ?? Bundle.main.url(forResource: "pour-beer", withExtension: "wav")
            ?? Bundle.main.url(forResource: "pour", withExtension: "wav")
        guard let url else {
            // Debugging aid for device logs: the resource did not make the bundle.
            print("\(name).wav missing, and no fallback")
            return nil
        }
        let player = try? AVAudioPlayer(contentsOf: url)
        if player == nil { print("\(url.lastPathComponent) found but AVAudioPlayer could not open it") }
        player?.volume = 0.8
        player?.prepareToPlay()
        players[name] = player
        return player
    }

    /// Ready the beer ahead of the first tap, so the first pour is not late;
    /// the other families load on their first pour.
    static func prepare() {
        _ = player(for: DrinkCatalog.default)
    }

    static func play(_ drink: Drink) {
        guard let player = player(for: drink) else { return }
        try? AVAudioSession.sharedInstance().setActive(true, options: [])
        player.currentTime = 0
        player.play()
    }
}
