import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6): no Xcode on this machine. Written against iOS 17 SDK
// APIs; the `ios-build` workflow is the first compiler to see it.

// The drinks half of the visual system: every glass is DRAWN, never an image, so
// it can fill on tap (Theme.pour) and drain over the 15 minutes of a drink.
// Vocabulary (docs/design/direction.md): a 2 pt outline in `primary` at 55 %, a
// 5 % `primary` glass fill, and one explicit liquid colour per drink so the
// content reads as the drink itself in both schemes.
//
// Since drinks come in families (1.0.6) the drawing is keyed by two BeerKit
// tokens rather than by the drink: a `GlassShape` (thirteen silhouettes serve
// every drink) and a `Liquid` (what colour is in it). A rose and a red share the
// wine glass; only the liquid differs.
//
// Geometry lives in a unit box (0…1 in x and y, y down) that is scaled to the
// view's frame, so one set of numbers serves the 150 pt hero and the 44 pt feed
// glass. Horizontal extent of the liquid is decided by CLIPPING to the glass
// silhouette (the liquid itself is a full-width rectangle), which is why only
// the vertical span of the cavity ("bowl") is tabulated per shape.

// MARK: - View

/// One glass, filled to `level` (0 = empty, 1 = to the brim). `size` is the
/// height; the width follows the shape's proportions. Decorative by itself: the
/// caller owns the VoiceOver label (see HomeView's feed row).
struct DrinkGlassView: View {
    let drink: Drink
    var level: Double
    var size: CGFloat = 72
    /// Head thickness multiplier: the hero foams the head up to 1.5 for the
    /// first beat of a pour. Everywhere else it is 1.
    var headBoost: CGFloat = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let fill = min(max(level, 0), 1)
        let glass = drink.glass
        // 2 pt at 72 pt, 1.2 pt at the feed's 44 pt: the outline keeps its
        // weight relative to the glass instead of going clumsy small.
        let lineWidth = max(1, size * 0.028)
        let outline = Color.primary.opacity(0.55)

        return ZStack {
            GlassSilhouette(glass: glass)
                .fill(Color.primary.opacity(0.05))

            // Liquid, foam and bubbles are clipped to the silhouette as one
            // layer, so the taper of the glass shapes the drink.
            ZStack {
                LiquidShape(glass: glass, level: fill)
                    .fill(DrinkGlassPalette.liquid(drink.liquid))
                if drink.hasHead {
                    FoamShape(glass: glass, level: fill, boost: headBoost)
                        .fill(DrinkGlassPalette.foam)
                }
                if glass == .flute {
                    BubblesShape(glass: glass, level: fill)
                        .fill(Color.white.opacity(0.75))
                }
            }
            .clipShape(GlassSilhouette(glass: glass))

            GlassSilhouette(glass: glass)
                .stroke(outline, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            // Stems, feet, handles: stroked only, never filled.
            GlassDecorationShape(glass: glass)
                .stroke(outline, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size * DrinkGlassGeometry.widthRatio(glass), height: size)
        // The pour: a change of `level` animates the liquid (and the foam that
        // rides on it). Reduce Motion cuts it to the 180 ms state change.
        .animation(reduceMotion ? Theme.quick : Theme.pour, value: fill)
        .accessibilityHidden(true)
    }
}

// MARK: - Locked feedback

/// The warning notification haptic, which `Theme.Haptics` does not carry: it
/// exists for exactly one thing in this app, a tap that was refused.
extension Haptics {
    static func warning() { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
}

/// "No." A control that refuses a tap shakes ±6 pt over 0.35 s, fired by
/// bumping `trigger`. Under Reduce Motion the same refusal reads as a quick
/// blink instead of a slide: no travel, same beat.
struct LockedShakeModifier: ViewModifier {
    var trigger: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceMotion {
            content.keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, opacity in
                view.opacity(opacity)
            } keyframes: { _ in
                KeyframeTrack {
                    LinearKeyframe(0.45, duration: 0.10)
                    LinearKeyframe(1.0, duration: 0.15)
                }
            }
        } else {
            content.keyframeAnimator(initialValue: CGFloat(0), trigger: trigger) { view, offset in
                view.offset(x: offset)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-6, duration: 0.09)
                    CubicKeyframe(6, duration: 0.09)
                    CubicKeyframe(-6, duration: 0.09)
                    CubicKeyframe(0, duration: 0.08)
                }
            }
        }
    }
}

extension View {
    /// Shakes this view once every time `trigger` changes (see
    /// `LockedShakeModifier`).
    func lockedShake(trigger: Int) -> some View {
        modifier(LockedShakeModifier(trigger: trigger))
    }
}

// MARK: - Head

extension GlassShape {
    /// Head thickness as a fraction of the glass height. A stout's head is the
    /// whole point of the drawing, so the tulip's is thicker than the others.
    /// Whether there is a head at all is the drink's call (`Drink.hasHead`).
    var headThickness: CGFloat { self == .tulip ? 0.12 : 0.07 }
}

// MARK: - Shapes

/// The silhouette that holds liquid (bowl only: stems and feet are decoration).
/// Not called `GlassShape`: that name is BeerKit's token for which glass.
private struct GlassSilhouette: Shape {
    let glass: GlassShape
    func path(in rect: CGRect) -> Path { DrinkGlassGeometry.bowlPath(glass, in: rect) }
}

/// Stems and feet: stroked lines that never hold liquid.
private struct GlassDecorationShape: Shape {
    let glass: GlassShape
    func path(in rect: CGRect) -> Path { DrinkGlassGeometry.decorationPath(glass, in: rect) }
}

/// A full-width slab from the bottom of the cavity up to the surface; the glass
/// silhouette clips it into shape. `level` is animatable, which is what makes
/// the pour (and the 15-minute drain) a real animation rather than a jump.
private struct LiquidShape: Shape {
    let glass: GlassShape
    var level: Double
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    func path(in rect: CGRect) -> Path {
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let bottom = DrinkGlassGeometry.cavity(glass, in: rect).maxY
        guard bottom > surface else { return Path() }
        return Path(CGRect(x: rect.minX, y: surface, width: rect.width, height: bottom - surface))
    }
}

/// The head on a beer: a cream band riding the liquid surface.
private struct FoamShape: Shape {
    let glass: GlassShape
    var level: Double
    /// Not animatable: the hero drives it frame by frame from its keyframes.
    var boost: CGFloat = 1
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    func path(in rect: CGRect) -> Path {
        // No head on a glass that is barely wet: the last seconds of a drain.
        guard level > 0.05 else { return Path() }
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let thickness = max(2, rect.height * glass.headThickness * boost)
        // The band sits entirely BELOW the surface: riding it half-out leaves a
        // white sliver hanging in the empty glass at low fills.
        let band = CGRect(x: rect.minX, y: surface,
                          width: rect.width, height: thickness)
        return Path(roundedRect: band, cornerRadius: thickness * 0.45)
    }
}

/// Three bubbles standing in the flute. Deliberately static: a repeating
/// animation in every feed row is a battery bill, and three sizes climbing the
/// glass already read as rising.
private struct BubblesShape: Shape {
    let glass: GlassShape
    var level: Double
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    func path(in rect: CGRect) -> Path {
        guard level > 0.2 else { return Path() }
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let bottom = DrinkGlassGeometry.cavity(glass, in: rect).maxY
        let column = bottom - surface
        let spots: [(x: CGFloat, rise: CGFloat, radius: CGFloat)] = [
            (0.44, 0.28, 0.030),
            (0.57, 0.54, 0.022),
            (0.48, 0.78, 0.015),
        ]
        var path = Path()
        for spot in spots {
            let radius = max(0.6, rect.height * spot.radius)
            let centre = CGPoint(x: rect.minX + spot.x * rect.width,
                                y: bottom - column * spot.rise)
            path.addEllipse(in: CGRect(x: centre.x - radius, y: centre.y - radius,
                                       width: radius * 2, height: radius * 2))
        }
        return path
    }
}

// MARK: - Geometry

private enum DrinkGlassGeometry {
    /// Width of the drawing box as a fraction of its height: a pint is stocky, a
    /// flute is a sliver, a martini is wide at the rim.
    static func widthRatio(_ glass: GlassShape) -> CGFloat {
        switch glass {
        case .pils: return 0.56
        case .pint: return 0.62
        case .stein: return 0.78          // the handle rides outside the body
        case .chalice: return 0.66
        case .tulip: return 0.62
        case .wine: return 0.60
        case .flute: return 0.42
        case .martini: return 0.64
        case .tumbler: return 0.62
        case .bottle: return 0.50         // a slim bottle, teat on top
        case .weizen: return 0.50
        case .shot: return 0.42
        case .highball: return 0.46
        }
    }

    /// Vertical span of the liquid cavity, as fractions of the box height.
    /// (Its horizontal extent comes from clipping to the silhouette.)
    static func bowl(_ glass: GlassShape) -> (top: CGFloat, bottom: CGFloat) {
        switch glass {
        case .pils: return (0.02, 0.97)
        case .pint: return (0.03, 0.96)
        case .stein: return (0.05, 0.95)
        case .chalice: return (0.05, 0.55)
        case .tulip: return (0.03, 0.96)
        case .wine: return (0.04, 0.52)
        case .flute: return (0.03, 0.57)
        case .martini: return (0.06, 0.52)
        case .tumbler: return (0.42, 0.97)
        case .bottle: return (0.30, 0.97)  // the body; collar and teat sit above
        case .weizen: return (0.02, 0.97)
        case .shot: return (0.52, 0.97)
        case .highball: return (0.03, 0.97)
        }
    }

    static func cavity(_ glass: GlassShape, in rect: CGRect) -> CGRect {
        let span = bowl(glass)
        return CGRect(x: rect.minX, y: rect.minY + span.top * rect.height,
                      width: rect.width, height: (span.bottom - span.top) * rect.height)
    }

    /// Where the surface of the drink sits for a given fill level.
    static func surfaceY(_ glass: GlassShape, level: Double, in rect: CGRect) -> CGFloat {
        let cavity = cavity(glass, in: rect)
        let fill = CGFloat(min(max(level, 0), 1))
        return cavity.maxY - cavity.height * fill
    }

    static func bowlPath(_ glass: GlassShape, in rect: CGRect) -> Path {
        var path = Path()
        switch glass {
        case .pils:
            // Tall tapered pint, softened at the base.
            path.move(to: p(0.07, 0.02, rect))
            path.addLine(to: p(0.93, 0.02, rect))
            path.addLine(to: p(0.80, 0.92, rect))
            path.addQuadCurve(to: p(0.72, 0.97, rect), control: p(0.79, 0.97, rect))
            path.addLine(to: p(0.28, 0.97, rect))
            path.addQuadCurve(to: p(0.20, 0.92, rect), control: p(0.21, 0.97, rect))
            path.closeSubpath()
        case .pint:
            // Nonic: straight sides with the bulge a hand's width down, the
            // British pint, and nothing like the tapered pils beside it.
            // Straight edges: a curved bulge reads as a bubble stuck to the
            // glass at 44 pt rather than as the step a nonic actually has.
            path.move(to: p(0.13, 0.03, rect))
            path.addLine(to: p(0.87, 0.03, rect))
            path.addLine(to: p(0.88, 0.24, rect))
            path.addLine(to: p(0.94, 0.30, rect))
            path.addLine(to: p(0.87, 0.36, rect))
            path.addLine(to: p(0.82, 0.90, rect))
            path.addQuadCurve(to: p(0.74, 0.96, rect), control: p(0.81, 0.96, rect))
            path.addLine(to: p(0.26, 0.96, rect))
            path.addQuadCurve(to: p(0.18, 0.90, rect), control: p(0.19, 0.96, rect))
            path.addLine(to: p(0.13, 0.36, rect))
            path.addLine(to: p(0.06, 0.30, rect))
            path.addLine(to: p(0.12, 0.24, rect))
            path.closeSubpath()
        case .stein:
            // The mug: a straight, heavy barrel taking the left two-thirds of
            // the box, with the handle drawn beside it (see `decorationPath`).
            path.move(to: p(0.08, 0.05, rect))
            path.addLine(to: p(0.64, 0.05, rect))
            path.addLine(to: p(0.64, 0.88, rect))
            path.addQuadCurve(to: p(0.56, 0.95, rect), control: p(0.64, 0.95, rect))
            path.addLine(to: p(0.16, 0.95, rect))
            path.addQuadCurve(to: p(0.08, 0.88, rect), control: p(0.08, 0.95, rect))
            path.closeSubpath()
        case .tulip:
            // Tulip pint: waisted low, flaring to the rim. The shape says stout
            // before the colour does.
            // A wide rim easing into a gently waisted body. Keep the waist
            // shallow: deeper and it reads as a vase rather than a beer.
            path.move(to: p(0.06, 0.03, rect))
            path.addLine(to: p(0.94, 0.03, rect))
            path.addCurve(to: p(0.82, 0.52, rect),
                          control1: p(0.92, 0.22, rect), control2: p(0.83, 0.36, rect))
            path.addLine(to: p(0.80, 0.90, rect))
            path.addQuadCurve(to: p(0.72, 0.96, rect), control: p(0.79, 0.96, rect))
            path.addLine(to: p(0.28, 0.96, rect))
            path.addQuadCurve(to: p(0.20, 0.90, rect), control: p(0.21, 0.96, rect))
            path.addLine(to: p(0.18, 0.52, rect))
            path.addCurve(to: p(0.06, 0.03, rect),
                          control1: p(0.17, 0.36, rect), control2: p(0.08, 0.22, rect))
            path.closeSubpath()
        case .chalice:
            // Chalice: a wide, shallow bowl on a short stem. Deliberately NOT a
            // tulip: at 44 pt a tulip and the wine glass are the same drawing,
            // and beer vs wine has to read from the silhouette alone.
            path.move(to: p(0.05, 0.04, rect))
            path.addLine(to: p(0.95, 0.04, rect))
            path.addCurve(to: p(0.62, 0.55, rect),
                          control1: p(0.93, 0.32, rect), control2: p(0.81, 0.55, rect))
            path.addQuadCurve(to: p(0.38, 0.55, rect), control: p(0.50, 0.58, rect))
            path.addCurve(to: p(0.05, 0.04, rect),
                          control1: p(0.19, 0.55, rect), control2: p(0.07, 0.32, rect))
            path.closeSubpath()
        case .wine:
            // Stemmed bowl: a rounded U under a wide rim.
            path.move(to: p(0.08, 0.04, rect))
            path.addCurve(to: p(0.50, 0.52, rect),
                          control1: p(0.09, 0.34, rect), control2: p(0.24, 0.52, rect))
            path.addCurve(to: p(0.92, 0.04, rect),
                          control1: p(0.76, 0.52, rect), control2: p(0.91, 0.34, rect))
            path.closeSubpath()
        case .flute:
            // Flute: narrow, near-straight, rounded at the bottom.
            path.move(to: p(0.20, 0.03, rect))
            path.addCurve(to: p(0.38, 0.52, rect),
                          control1: p(0.23, 0.28, rect), control2: p(0.34, 0.42, rect))
            path.addQuadCurve(to: p(0.62, 0.52, rect), control: p(0.50, 0.60, rect))
            path.addCurve(to: p(0.80, 0.03, rect),
                          control1: p(0.66, 0.42, rect), control2: p(0.77, 0.28, rect))
            path.closeSubpath()
        case .martini:
            // Martini: a straight-sided cone.
            path.move(to: p(0.03, 0.06, rect))
            path.addLine(to: p(0.97, 0.06, rect))
            path.addLine(to: p(0.53, 0.50, rect))
            path.addQuadCurve(to: p(0.47, 0.50, rect), control: p(0.50, 0.53, rect))
            path.closeSubpath()
        case .tumbler:
            // Tumbler: short, barely tapered, heavy rounded base.
            path.move(to: p(0.13, 0.42, rect))
            path.addLine(to: p(0.87, 0.42, rect))
            path.addLine(to: p(0.84, 0.90, rect))
            path.addQuadCurve(to: p(0.75, 0.97, rect), control: p(0.84, 0.97, rect))
            path.addLine(to: p(0.25, 0.97, rect))
            path.addQuadCurve(to: p(0.16, 0.90, rect), control: p(0.16, 0.97, rect))
            path.closeSubpath()
        case .bottle:
            // Feeding bottle: a straight body on a rounded base. The collar
            // and teat are decoration above it (see `decorationPath`), so the
            // milk never climbs into the teat.
            path.move(to: p(0.14, 0.30, rect))
            path.addLine(to: p(0.86, 0.30, rect))
            path.addLine(to: p(0.86, 0.88, rect))
            path.addQuadCurve(to: p(0.76, 0.97, rect), control: p(0.86, 0.97, rect))
            path.addLine(to: p(0.24, 0.97, rect))
            path.addQuadCurve(to: p(0.14, 0.88, rect), control: p(0.14, 0.97, rect))
            path.closeSubpath()
        case .weizen:
            // Wheat-beer vase: a slim foot, waisted low, swelling out towards
            // the top and drawing in a touch at the rim. Taller and narrower
            // than the tulip, so a witbier and a stout differ at 44 pt.
            path.move(to: p(0.14, 0.02, rect))
            path.addLine(to: p(0.86, 0.02, rect))
            path.addCurve(to: p(0.68, 0.70, rect),
                          control1: p(0.96, 0.16, rect), control2: p(0.80, 0.46, rect))
            path.addQuadCurve(to: p(0.73, 0.91, rect), control: p(0.66, 0.82, rect))
            path.addQuadCurve(to: p(0.64, 0.97, rect), control: p(0.74, 0.97, rect))
            path.addLine(to: p(0.36, 0.97, rect))
            path.addQuadCurve(to: p(0.27, 0.91, rect), control: p(0.26, 0.97, rect))
            path.addQuadCurve(to: p(0.32, 0.70, rect), control: p(0.34, 0.82, rect))
            path.addCurve(to: p(0.14, 0.02, rect),
                          control1: p(0.20, 0.46, rect), control2: p(0.04, 0.16, rect))
            path.closeSubpath()
        case .shot:
            // Shot glass: the tumbler's idea, smaller and narrower, in the
            // lower half of the box so it stands as short as it is. The heavy
            // base is a stroke across the bottom (see `decorationPath`).
            path.move(to: p(0.12, 0.52, rect))
            path.addLine(to: p(0.88, 0.52, rect))
            path.addLine(to: p(0.81, 0.92, rect))
            path.addQuadCurve(to: p(0.74, 0.97, rect), control: p(0.80, 0.97, rect))
            path.addLine(to: p(0.26, 0.97, rect))
            path.addQuadCurve(to: p(0.19, 0.92, rect), control: p(0.20, 0.97, rect))
            path.closeSubpath()
        case .highball:
            // Highball: tall and straight, a whisker of taper, square base.
            // Gin tonic, mojito, water and cola all live in it; the liquid
            // tells them apart.
            path.move(to: p(0.10, 0.03, rect))
            path.addLine(to: p(0.90, 0.03, rect))
            path.addLine(to: p(0.88, 0.91, rect))
            path.addQuadCurve(to: p(0.80, 0.97, rect), control: p(0.88, 0.97, rect))
            path.addLine(to: p(0.20, 0.97, rect))
            path.addQuadCurve(to: p(0.12, 0.91, rect), control: p(0.12, 0.97, rect))
            path.closeSubpath()
        }
        return path
    }

    static func decorationPath(_ glass: GlassShape, in rect: CGRect) -> Path {
        var path = Path()
        switch glass {
        case .pils, .pint, .tulip, .tumbler, .weizen, .highball:
            break // nothing under the glass
        case .stein:
            // The handle: a squared-off C hung off the mug's right wall, the
            // one drink whose decoration sits beside the glass, not under it.
            path.move(to: p(0.64, 0.24, rect))
            path.addLine(to: p(0.86, 0.30, rect))
            path.addQuadCurve(to: p(0.92, 0.46, rect), control: p(0.93, 0.36, rect))
            path.addQuadCurve(to: p(0.84, 0.62, rect), control: p(0.91, 0.58, rect))
            path.addLine(to: p(0.64, 0.70, rect))
        case .chalice:
            addStem(&path, in: rect, top: 0.55, halfWidth: 0.055, footWidth: 0.46, footY: 0.94)
        case .wine:
            addStem(&path, in: rect, top: 0.52, halfWidth: 0.035, footWidth: 0.54, footY: 0.94)
        case .flute:
            addStem(&path, in: rect, top: 0.56, halfWidth: 0.055, footWidth: 0.66, footY: 0.94)
        case .martini:
            addStem(&path, in: rect, top: 0.50, halfWidth: 0.030, footWidth: 0.44, footY: 0.94)
        case .bottle:
            // Collar: a ring narrower than the shoulders, standing on the body.
            path.move(to: p(0.22, 0.30, rect))
            path.addLine(to: p(0.22, 0.21, rect))
            path.addLine(to: p(0.78, 0.21, rect))
            path.addLine(to: p(0.78, 0.30, rect))
            // Teat: a dome on the collar.
            path.move(to: p(0.36, 0.21, rect))
            path.addCurve(to: p(0.64, 0.21, rect),
                          control1: p(0.38, 0.02, rect), control2: p(0.62, 0.02, rect))
            // Measuring ticks down the left wall: at 44 pt they are what say
            // "baby bottle" rather than "jar with a lid".
            for y in [0.45, 0.58, 0.71, 0.84] as [CGFloat] {
                path.move(to: p(0.14, y, rect))
                path.addLine(to: p(0.28, y, rect))
            }
        case .shot:
            // The thick glass floor: one line across, wall to wall, so the
            // little glass reads as heavy and not as a thimble.
            path.move(to: p(0.19, 0.86, rect))
            path.addLine(to: p(0.81, 0.86, rect))
        }
        return path
    }

    /// Two stem lines down to a foot drawn as one round-capped line: it stays
    /// legible at 44 pt, where a stroked ellipse turns to mush.
    private static func addStem(_ path: inout Path, in rect: CGRect,
                                top: CGFloat, halfWidth: CGFloat,
                                footWidth: CGFloat, footY: CGFloat) {
        path.move(to: p(0.5 - halfWidth, top, rect))
        path.addLine(to: p(0.5 - halfWidth, footY, rect))
        path.move(to: p(0.5 + halfWidth, top, rect))
        path.addLine(to: p(0.5 + halfWidth, footY, rect))
        path.move(to: p(0.5 - footWidth / 2, footY, rect))
        path.addLine(to: p(0.5 + footWidth / 2, footY, rect))
    }

    /// Unit box (0…1, y down) → the view's rect.
    private static func p(_ x: CGFloat, _ y: CGFloat, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
    }
}

// MARK: - Palette

/// The drinks are the only place in the app with colours beyond Pint Amber, and
/// they are content, not chrome: each liquid is an explicit, scheme-aware colour
/// (DESIGN.md `liquid-*`). Internal: the hero washes its disc, its drops and
/// its family strip in the liquid of the drink on it.
enum DrinkGlassPalette {
    static func liquid(_ liquid: Liquid) -> Color {
        switch liquid {
        case .amber: return Theme.accent       // pint amber, the house colour
        case .copper: return copper
        case .hazy: return hazy
        case .blond: return blond
        case .special: return special
        case .stout: return stout
        case .red: return red
        case .white: return white
        case .rose: return rose
        case .orange: return orange
        case .bubbles: return bubbles
        case .whisky: return whisky
        case .clear: return clear
        case .gold: return gold
        case .green: return green
        case .cola: return cola
        case .water: return water
        case .milk: return milk
        }
    }

    /// Copper: an ale, a shade deeper than the house pils.
    static let copper = paired(light: (0.80, 0.46, 0.05), dark: (0.91, 0.58, 0.14))
    /// Cloudy pale straw: a witbier is the one beer you cannot see through.
    static let hazy = paired(light: (0.93, 0.86, 0.58), dark: (0.95, 0.89, 0.64))
    /// Pale gold, lighter than the house amber.
    static let blond = paired(light: (0.95, 0.78, 0.30), dark: (0.97, 0.83, 0.40))
    /// Near-black with a red cast, so it is a drink and not a hole.
    static let stout = paired(light: (0.16, 0.09, 0.06), dark: (0.24, 0.14, 0.09))
    /// Deep amber: a dubbel, a tripel or a bock.
    static let special = paired(light: (0.55, 0.22, 0.03), dark: (0.72, 0.33, 0.08))
    /// Burgundy, lifted in dark mode so it never reads as a hole in the glass.
    static let red = paired(light: (0.45, 0.08, 0.19), dark: (0.62, 0.13, 0.27))
    /// Pale straw.
    static let white = paired(light: (0.94, 0.90, 0.66), dark: (0.95, 0.92, 0.72))
    /// Pink.
    static let rose = paired(light: (0.93, 0.62, 0.66), dark: (0.95, 0.68, 0.72))
    /// Orange wine and the spritz.
    /// Deeper and redder than the house amber, so it never reads as a pils
    /// in dark mode.
    static let orange = paired(light: (0.90, 0.45, 0.15), dark: (0.94, 0.52, 0.22))
    /// Pale gold.
    static let bubbles = paired(light: (0.93, 0.82, 0.50), dark: (0.96, 0.87, 0.58))
    /// Pale green.
    static let green = paired(light: (0.60, 0.81, 0.56), dark: (0.66, 0.87, 0.62))
    /// Caramel.
    static let whisky = paired(light: (0.74, 0.44, 0.11), dark: (0.85, 0.54, 0.18))
    /// Gin, vodka, jenever: a cool tint just strong enough that a full glass
    /// does not look empty.
    static let clear = paired(light: (0.78, 0.86, 0.92), dark: (0.70, 0.78, 0.86))
    /// Tequila and the margarita.
    static let gold = paired(light: (0.90, 0.74, 0.36), dark: (0.94, 0.80, 0.44))
    /// Dark brown, lifted in dark mode like the stout.
    static let cola = paired(light: (0.24, 0.12, 0.06), dark: (0.34, 0.18, 0.10))
    /// Pale blue: water has to be some colour or the glass reads as empty.
    static let water = paired(light: (0.70, 0.84, 0.95), dark: (0.62, 0.76, 0.90))
    /// Warm milk white: a touch warmer than the foam, so a full bottle does not
    /// read as the head of a beer, and still visible on a white ground.
    static let milk = paired(light: (0.96, 0.94, 0.88), dark: (0.92, 0.90, 0.84))
    /// The head: cream rather than pure white, so it reads on both grounds.
    static let foam = paired(light: (0.99, 0.98, 0.94), dark: (0.94, 0.92, 0.87))

    private static func paired(light: (CGFloat, CGFloat, CGFloat),
                               dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(UIColor { trait in
            let rgb = trait.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
    }
}

// MARK: - Previews

#Preview("Glasses") {
    ScrollView {
        VStack(alignment: .leading, spacing: 24) {
            ForEach(DrinkFamily.allCases, id: \.self) { family in
                HStack(alignment: .bottom, spacing: 8) {
                    ForEach(DrinkCatalog.drinks(in: family)) { drink in
                        DrinkGlassView(drink: drink, level: 0.8, size: 72)
                    }
                }
            }
        }
        .padding()
    }
}
