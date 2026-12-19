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

/// One rendered glass, filled to `level`, `size` tall and 0.75 of that wide
/// (the frames are 3:4 portrait, the glass in their lower three quarters).
/// Animatable on `level`, so an animated pour walks the frames instead of
/// jumping. Decorative: the caller owns the VoiceOver label.
struct DrinkGlassImageView: View, Animatable {
    let drink: Drink
    var level: Double
    var size: CGFloat
    /// The hero's pour beat: the glass stretches up a touch from its foot.
    var headBoost: CGFloat = 1

    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    init(drink: Drink, level: Double, size: CGFloat, headBoost: CGFloat = 1) {
        self.drink = drink
        self.level = level
        self.size = size
        self.headBoost = headBoost
    }

    /// The rendered fills, in percent.
    static let fills = [0, 20, 40, 60, 80, 100]

    var body: some View {
        let frames = Self.frames(for: level)
        ZStack {
            image(fill: frames.lower)
            if frames.upper != frames.lower, frames.blend > 0.001 {
                image(fill: frames.upper)
                    .opacity(frames.blend)
            }
        }
        .frame(width: size * 0.75, height: size)
        .scaleEffect(x: 1, y: 1 + (headBoost - 1) * 0.1, anchor: .bottom)
        .accessibilityHidden(true)
    }

    private func image(fill: Int) -> some View {
        Image(Self.assetName(drink, fill: fill))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
    }

    // MARK: Frames

    /// The exact asset name for one frame: `glass-pils-060`.
    static func assetName(_ drink: Drink, fill: Int) -> String {
        "glass-\(drink.id)-\(String(format: "%03d", fill))"
    }

    /// The rendered fills either side of `level` and how far between them:
    /// 0.5 is frame 040 under frame 060 at 50 %.
    static func frames(for level: Double) -> (lower: Int, upper: Int, blend: Double) {
        let percent = min(max(level, 0), 1) * 100
        let step = 20.0
        let lowerIndex = min(Int(percent / step), fills.count - 1)
        let upperIndex = min(lowerIndex + 1, fills.count - 1)
        let lower = fills[lowerIndex]
        let upper = fills[upperIndex]
        let blend = upper == lower ? 0 : (percent - Double(lower)) / step
        return (lower, upper, min(max(blend, 0), 1))
    }

    // MARK: Availability

    /// True when all six frames of a drink are in the bundle. Looked up once
    /// per drink per launch: the catalogue does not change while running.
    @MainActor
    static func available(_ drink: Drink) -> Bool {
        if let known = availability[drink.id] { return known }
        let found = fills.allSatisfy { UIImage(named: assetName(drink, fill: $0)) != nil }
        availability[drink.id] = found
        return found
    }

    @MainActor private static var availability: [String: Bool] = [:]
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
            // 1.2 x: the render's glass fills the lower three quarters of its
            // frame, so this makes it stand about as tall as the drawn one.
            DrinkGlassImageView(drink: drink, level: level, size: size * 1.2)
        } else {
            DrinkGlassView(drink: drink, level: level, size: size)
        }
    }
}
