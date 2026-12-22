import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6, rendered glasses): no Xcode on this machine. Written
// against the iOS 17 SDK; the `ios-build` workflow is the first compiler to
// see it.

// Photoreal glasses are pre-rendered, not drawn (Tim on the SceneKit glass:
// "echt heel lelijk, totaal niet fotorealistisch"). Every drink is rendered in
// Blender Cycles on the server at six fills, as PNGs with a transparent
// background and the glass's own soft shadow baked in, and shipped in
// `Glasses.xcassets` as `glass-<drink id>-<fill>`, fill one of 000, 020, 040,
// 060, 080, 100 (480 x 640 px, universal, single scale, lossy compression).
//
// Between two frames the upper one fades in over the lower, so a 15-minute
// drain is continuous and a pour sweeps through all six. A drink with any
// frame missing is "not rendered yet" and falls back to the drawn glass.

// MARK: - View

/// One rendered glass, filled to `level`, `size` tall and as wide as the
/// render's own proportions (320 x 533 frames today). Animatable, so an
/// animated level walks the frames instead of jumping. Decorative: the caller
/// owns the VoiceOver label.
///
/// A pour is not the six frames stepping (Tim on build 54: "de animatie moet
/// smoother, het is nu te houterig, en je wilt meer schuim dat het langzamer
/// vult alsof het echt gebeurt"). While `reveal` runs 0 to 1 the empty frame
/// sits underneath and the full frame is revealed from the liquid's floor up
/// to its rim, a band of foam riding the edge on beers. Then `settle` runs 0
/// to 1 and the tall-head frame (`glass-<id>-head`, beers only) fades into
/// the normal full frame, so the head visibly sinks. At rest both are 1.
struct DrinkGlassImageView: View, Animatable {
    let drink: Drink
    var level: Double
    var size: CGFloat
    /// The hero's pour beat: the glass stretches up a touch from its foot.
    var headBoost: CGFloat = 1
    /// The pour's progress, floor to rim. 1 (the default) is "not pouring".
    var reveal: Double = 1
    /// The head settling after a pour. 1 (the default) is "settled".
    var settle: Double = 1

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { AnimatablePair(level, AnimatablePair(reveal, settle)) }
        set {
            level = newValue.first
            reveal = newValue.second.first
            settle = newValue.second.second
        }
    }

    init(drink: Drink, level: Double, size: CGFloat, headBoost: CGFloat = 1,
         reveal: Double = 1, settle: Double = 1) {
        self.drink = drink
        self.level = level
        self.size = size
        self.headBoost = headBoost
        self.reveal = reveal
        self.settle = settle
    }

    /// The drawn fills, in percent: every 5 %, so a draining glass steps
    /// 21 times instead of 6 (Tim, 2026-12-21: "die vulstanden veel smoother").
    static let fills = Array(stride(from: 0, through: 100, by: 5))

    var body: some View {
        let width = size * Self.aspect(drink)
        Group {
            if reveal < 0.999 {
                pouring
            } else {
                resting
            }
        }
        .frame(width: width, height: size)
        .scaleEffect(x: 1, y: 1 + (headBoost - 1) * 0.1, anchor: .bottom)
        .accessibilityHidden(true)
    }

    /// The level frames, crossfaded, with the tall head fading out on top
    /// while a fresh pour settles.
    private var resting: some View {
        let frames = Self.frames(for: level)
        let headOpacity = 1 - min(max(settle, 0), 1)
        return ZStack {
            image(Self.assetName(drink, fill: frames.lower))
            if frames.upper != frames.lower, frames.blend > 0.001 {
                image(Self.assetName(drink, fill: frames.upper))
                    .opacity(frames.blend)
            }
            if headOpacity > 0.001, Self.hasHeadFrame(drink) {
                image(Self.headName(drink))
                    .opacity(headOpacity)
            }
        }
    }

    /// The pour: empty glass under, full glass revealed from the floor up.
    private var pouring: some View {
        let cavity = Self.cavity(drink.glass)
        let progress = CGFloat(min(max(reveal, 0), 1))
        // The edge, as a fraction of the frame from the top.
        let edge = cavity.floor - (cavity.floor - cavity.rim) * progress
        let full = Self.assetName(drink, fill: 100)
        // Twice the drawn head (0.07 of the glass, 0.12 on a stout's tulip).
        let foam = size * (cavity.floor - cavity.rim) * (drink.glass == .tulip ? 0.24 : 0.14)
        return ZStack {
            image(Self.assetName(drink, fill: 0))
            image(full)
                .mask(alignment: .top) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: size * edge)
                        Rectangle()
                    }
                }
            if drink.hasHead, progress > 0.01 {
                // The head riding the rising surface, shaped by the full
                // frame's own alpha so it is exactly as wide as the glass.
                LinearGradient(colors: [DrinkGlassPalette.foam, DrinkGlassPalette.foam.opacity(0.85)],
                               startPoint: .top, endPoint: .bottom)
                    .clipShape(RoundedRectangle(cornerRadius: foam * 0.4, style: .continuous))
                    .frame(height: foam)
                    .offset(y: size * edge - foam)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .mask { image(full) }
                    .opacity(min(Double(progress) / 0.06, 1))
            }
        }
    }

    private func image(_ name: String) -> some View {
        Image(name)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }

    // MARK: Frames

    /// The exact asset name for one frame: `glass-pils-060`.
    static func assetName(_ drink: Drink, fill: Int) -> String {
        "glass-\(drink.id)-\(String(format: "%03d", fill))"
    }

    /// The tall-head frame a pour settles from: `glass-pils-head`.
    static func headName(_ drink: Drink) -> String {
        "glass-\(drink.id)-head"
    }

    /// The rendered fills either side of `level` and how far between them:
    /// 0.5 is frame 040 under frame 060 at 50 %.
    static func frames(for level: Double) -> (lower: Int, upper: Int, blend: Double) {
        let percent = min(max(level, 0), 1) * 100
        let step = 5.0
        let lowerIndex = min(Int(percent / step), fills.count - 1)
        let upperIndex = min(lowerIndex + 1, fills.count - 1)
        let lower = fills[lowerIndex]
        let upper = fills[upperIndex]
        let blend = upper == lower ? 0 : (percent - Double(lower)) / step
        return (lower, upper, min(max(blend, 0), 1))
    }

    /// Where the liquid runs in the renders, as fractions of the frame height
    /// from the top: its floor (an empty glass) and its surface at a full
    /// fill. Measured on the 320 x 533 renders of 2026-12-20 (crop from 10 %) by diffing each
    /// level frame against the empty one down the centre of the glass and
    /// fitting a line through 020 to 080, then remapped to the 320 x 590 crop from
    /// 2 % that keeps the thick heads. Re-measure if the camera changes.
    static func cavity(_ glass: GlassShape) -> (floor: CGFloat, rim: CGFloat) {
        // From the sketch geometry: 0.105 + 0.728 x (FLOOR(1-S) + S x unit y) of the cavity's floor and
        // the rim (tools/sketch/sketch_glasses.py --cavity prints this table).
        switch glass {
        case .vaasje: return (0.76, 0.37)
        case .fluitje: return (0.64, 0.19)
        case .pint: return (0.79, 0.18)
        case .stein: return (0.78, 0.19)
        case .tulip: return (0.74, 0.20)
        case .tulp: return (0.56, 0.16)
        case .bolleke: return (0.61, 0.36)
        case .teku: return (0.55, 0.13)
        case .chalice: return (0.55, 0.26)
        case .wine: return (0.53, 0.25)
        case .flute: return (0.51, 0.13)
        case .martini: return (0.47, 0.30)
        case .tumbler: return (0.72, 0.44)
        case .bottle: return (0.80, 0.32)
        case .weizen: return (0.79, 0.12)
        case .shot: return (0.74, 0.57)
        case .highball: return (0.80, 0.23)
        }
    }

    // MARK: Availability

    /// True when all six frames of a drink are in the bundle. Looked up once
    /// per drink per launch: the catalogue does not change while running.
    @MainActor
    static func available(_ drink: Drink) -> Bool {
        if let known = availability[drink.id] { return known }
        let images = fills.map { UIImage(named: assetName(drink, fill: $0)) }
        let found = images.allSatisfy { $0 != nil }
        availability[drink.id] = found
        if let first = images.first ?? nil, first.size.height > 0 {
            aspects[drink.id] = first.size.width / first.size.height
        }
        return found
    }

    /// True when the tall-head frame exists (beers, once rendered).
    @MainActor
    static func hasHeadFrame(_ drink: Drink) -> Bool {
        if let known = heads[drink.id] { return known }
        let found = drink.hasHead && UIImage(named: headName(drink)) != nil
        heads[drink.id] = found
        return found
    }

    /// Width over height of the drink's frames; 0.6 until looked up.
    @MainActor
    static func aspect(_ drink: Drink) -> CGFloat {
        if aspects[drink.id] == nil { _ = available(drink) }
        return aspects[drink.id] ?? 0.6
    }

    @MainActor private static var availability: [String: Bool] = [:]
    @MainActor private static var heads: [String: Bool] = [:]
    @MainActor private static var aspects: [String: CGFloat] = [:]
}

// MARK: - Best available

/// The glass the small places draw (feed row, map pin and callout, the All
/// drinks sheet): the rendered one when its frames are in the bundle, else
/// the drawn one. Both stand about `size` tall; the image is a photo, so it still
/// reads at 32 pt, and it is cheaper to composite than the layered drawing.
struct DrinkGlassArt: View {
    let drink: Drink
    var level: Double
    var size: CGFloat

    var body: some View {
        if DrinkGlassImageView.available(drink) {
            // 1.2 x: the render's glass stands in about the top 80 % of its
            // frame (the shadow below), so this makes it about as tall as the
            // drawn one.
            DrinkGlassImageView(drink: drink, level: level, size: size * 1.2)
        } else {
            DrinkGlassView(drink: drink, level: level, size: size)
        }
    }
}
