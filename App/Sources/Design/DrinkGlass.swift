import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6, illustrated glasses): no Xcode on this machine.
// Written against iOS 17 SDK APIs; the `ios-build` workflow is the first
// compiler to see it.

// The drinks half of the visual system: every glass is DRAWN, never an image, so
// it can fill on tap (Theme.pour) and drain over the 15 minutes of a drink.
//
// Illustrated, not outlined (Gijs via Tim, 2026-12-19: "ipv die glazen logo's
// die er nu zijn, mooiere glazen zoals ook bij BWM"). Layers, back to front:
// a ground shadow, the glass body as a cylinder gradient, the liquid (shaded
// top to bottom, a meniscus, static bubbles in beer), the foam as a cloud with
// a drip at the brim, highlight stripes, the outline, an inner glint, then
// stems, handles and caps. Every layer is a Shape or a gradient; the only blur
// is the ground shadow, and the shadow, the glint and the beer bubbles are
// skipped under 50 pt so the feed and the map stay cheap and clean. Nothing
// animates but the level.
//
// The drawing is keyed by two BeerKit tokens rather than by the drink: a
// `GlassShape` (seventeen silhouettes serve every drink) and a `Liquid` (what
// colour is in it). A rose and a red share the wine glass; only the liquid
// differs.
//
// Geometry lives in a unit box (0…1 in x and y, y down) that is scaled to the
// view's frame, so one set of numbers serves the 119 pt hero glass and the
// 44 pt feed glass. Horizontal extent of the liquid is decided by CLIPPING to
// the glass silhouette (the liquid itself is a full-width rectangle), which is
// why only the vertical span of the cavity ("bowl") is tabulated per shape.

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
    @Environment(\.colorScheme) private var colorScheme

    /// Below this the glass is a feed or map icon: no shadow, glint or beer
    /// bubbles, which only add noise and draw cost at 44 pt.
    private static let detailThreshold: CGFloat = 50

    var body: some View {
        let fill = min(max(level, 0), 1)
        let glass = drink.glass
        let width = size * DrinkGlassGeometry.widthRatio(glass)
        let detailed = size >= Self.detailThreshold
        let isDark = colorScheme == .dark
        // 1.7 pt at 72 pt, 1.1 pt at the feed's 44 pt: a touch finer than the
        // old line icon, because the shading now carries the form.
        let lineWidth = max(1, size * 0.024)
        // An amber drink on the amber wash needs the firmer edge to separate.
        let outline = Color.primary.opacity(DrinkGlassPalette.isAmberLike(drink.liquid) ? 0.65 : 0.55)
        let silhouette = GlassSilhouette(glass: glass)
        let bubbleSpots: [BubbleSpot]? = glass == .flute
            ? BubbleSpot.flute
            : (drink.family == .beer && detailed ? BubbleSpot.beer : nil)

        return ZStack {
            // 5. Ground shadow: the glass stands on the disc instead of floating.
            if detailed {
                Ellipse()
                    // Black in both schemes: the label colour would glow white
                    // under a glass on a dark ground.
                    .fill(Color(UIColor { trait in
                        UIColor.black.withAlphaComponent(trait.userInterfaceStyle == .dark ? 0.22 : 0.10)
                    }))
                    .frame(width: width * 0.7, height: size * 0.05)
                    .blur(radius: 2)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .offset(y: size * 0.02)
            }

            // 1. Glass body: darker at both walls, clearer in the middle, so
            // the bowl reads as a cylinder.
            silhouette.fill(DrinkGlassPalette.glassBody)
            if glass == .stein {
                // The handle is glass too: a band of the body under its line.
                GlassDecorationShape(glass: glass)
                    .stroke(DrinkGlassPalette.glassBody,
                            style: StrokeStyle(lineWidth: lineWidth * 3, lineCap: .round, lineJoin: .round))
            }

            // 2-3. Liquid, meniscus, bubbles, heavy base and foam, clipped to
            // the silhouette as one layer, so the taper of the glass shapes
            // the drink.
            ZStack {
                LiquidShape(glass: glass, level: fill)
                    .fill(LinearGradient(colors: [DrinkGlassPalette.liquidTop(drink.liquid),
                                                  DrinkGlassPalette.liquidBottom(drink.liquid)],
                                         startPoint: .top, endPoint: .bottom))
                if let bubbleSpots {
                    BubblesShape(glass: glass, level: fill, spots: bubbleSpots)
                        .fill(Color.white.opacity(glass == .flute ? 0.75 : 0.35))
                }
                if !drink.hasHead {
                    MeniscusShape(glass: glass, level: fill)
                        .fill(DrinkGlassPalette.liquidTop(drink.liquid)
                            .opacity(DrinkGlassPalette.isWine(drink.liquid) ? 0.8 : 0.6))
                    if DrinkGlassPalette.isDark(drink.liquid) {
                        // A lighter ring, so a cola or a stout is not a hole.
                        MeniscusShape(glass: glass, level: fill)
                            .stroke(DrinkGlassPalette.liquidTop(drink.liquid).opacity(0.9), lineWidth: 1)
                    }
                }
                if glass == .shot || glass == .tumbler || glass == .vaasje {
                    // Heavy glass: a darker band across the bottom tenth.
                    BaseBandShape(glass: glass)
                        .fill(LinearGradient(colors: [Color.primary.opacity(0.04), Color.primary.opacity(0.16)],
                                             startPoint: .top, endPoint: .bottom))
                }
                if drink.hasHead {
                    // A faint inner shadow first: the same cloud, 1 pt lower.
                    FoamShape(glass: glass, level: fill, boost: headBoost)
                        .fill(Color.primary.opacity(0.06))
                        .offset(y: 1)
                    FoamShape(glass: glass, level: fill, boost: headBoost)
                        .fill(DrinkGlassPalette.foam)
                }
            }
            .clipShape(silhouette)

            // 1b. Reflections: a soft stripe down the left third and a thin
            // one near the right wall, over the drink as on real glass.
            HighlightStripes(width: width, height: size, strength: isDark ? 0.25 : 0.35)
                .clipShape(silhouette)

            // 3b. The drip: one run of foam down the outside at the brim,
            // only when the glass is full.
            if drink.hasHead {
                FoamDripShape(glass: glass)
                    .fill(DrinkGlassPalette.foam)
                    .opacity(min(max((fill - 0.95) / 0.05, 0), 1))
            }

            // 4. Outline, then the inner glint along the left half.
            silhouette
                .stroke(outline, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            if detailed {
                silhouette
                    .stroke(Color.white.opacity(isDark ? 0.20 : 0.30), lineWidth: 1)
                    .padding(lineWidth)
                    .mask {
                        LinearGradient(colors: [.white, .white, .clear],
                                       startPoint: .leading, endPoint: .center)
                    }
            }

            // 6. The bottle's cap: a soft blue-white dome under its line.
            if glass == .bottle {
                BottleCapShape()
                    .fill(Color(red: 0.86, green: 0.92, blue: 1.0).opacity(isDark ? 0.35 : 0.6))
            }
            // Stems, feet, handles, collars: stroked only.
            GlassDecorationShape(glass: glass)
                .stroke(outline, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
        }
        .frame(width: width, height: size)
        // The pour: a change of `level` animates the liquid (and everything
        // that rides on it). Reduce Motion cuts it to the 180 ms state change.
        .animation(reduceMotion ? Theme.quick : Theme.pour, value: fill)
        .accessibilityHidden(true)
    }
}

/// Two soft vertical reflections, drawn full height and clipped to the glass
/// by the caller. Gradient edges, so they read as light rather than paint.
private struct HighlightStripes: View {
    let width: CGFloat
    let height: CGFloat
    let strength: Double

    var body: some View {
        ZStack {
            stripe(centre: 0.24, span: 0.10, opacity: strength)
            stripe(centre: 0.84, span: 0.04, opacity: strength / 2)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
    }

    private func stripe(centre: CGFloat, span: CGFloat, opacity: Double) -> some View {
        Rectangle()
            .fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(opacity), .white.opacity(0)],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: width * span, height: height)
            .offset(x: (centre - 0.5) * width)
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

/// The curve of the surface seen from just above: a flat ellipse the width of
/// the glass, 4 % of its height, riding the level.
private struct MeniscusShape: Shape {
    let glass: GlassShape
    var level: Double
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    func path(in rect: CGRect) -> Path {
        guard level > 0.02 else { return Path() }
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let height = max(1.5, rect.height * 0.04)
        return Path(ellipseIn: CGRect(x: rect.minX, y: surface - height / 2,
                                      width: rect.width, height: height))
    }
}

/// The head as a cloud: a band whose top edge is a row of soft humps of
/// varying height, drawn as one contour so nothing cancels out. It sits
/// entirely BELOW the surface: riding it half-out leaves foam hanging in the
/// empty glass at low fills.
private struct FoamShape: Shape {
    let glass: GlassShape
    var level: Double
    /// Not animatable: the hero drives it frame by frame from its keyframes.
    var boost: CGFloat = 1
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }

    /// Relative width and height of each hump, left to right. Fixed, so every
    /// pils wears the same head.
    private static let humps: [(width: CGFloat, height: CGFloat)] = [
        (0.9, 0.7), (1.2, 1.0), (0.8, 0.75), (1.1, 0.95), (0.9, 0.8), (1.0, 0.9),
    ]

    func path(in rect: CGRect) -> Path {
        // No head on a glass that is barely wet: the last seconds of a drain.
        guard level > 0.05 else { return Path() }
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let thickness = max(2, rect.height * glass.headThickness * boost)
        let bump = thickness * 0.4
        let base = surface + bump
        let total = Self.humps.reduce(CGFloat(0)) { $0 + $1.width }

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: surface + thickness))
        path.addLine(to: CGPoint(x: rect.minX, y: base))
        var x = rect.minX
        for hump in Self.humps {
            let next = x + rect.width * hump.width / total
            // A quad curve's apex is half way to its control point.
            path.addQuadCurve(to: CGPoint(x: next, y: base),
                              control: CGPoint(x: (x + next) / 2, y: base - 2 * bump * hump.height))
            x = next
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: surface + thickness))
        path.closeSubpath()
        return path
    }
}

/// One run of foam down the outside of the glass at the right of the rim.
/// The caller fades it in over the last 5 % of a fill.
private struct FoamDripShape: Shape {
    let glass: GlassShape
    func path(in rect: CGRect) -> Path {
        let rim = DrinkGlassGeometry.rimRight(glass)
        let width = rect.width * 0.06
        let drip = CGRect(x: rect.minX + rim.x * rect.width - width / 2,
                          y: rect.minY + rim.y * rect.height,
                          width: width, height: rect.height * 0.10)
        return Path(roundedRect: drip, cornerRadius: width / 2)
    }
}

/// The bottom tenth of the cavity: thick glass under a shot or a tumbler.
private struct BaseBandShape: Shape {
    let glass: GlassShape
    func path(in rect: CGRect) -> Path {
        let cavity = DrinkGlassGeometry.cavity(glass, in: rect)
        let band = cavity.height * 0.10
        return Path(CGRect(x: rect.minX, y: cavity.maxY - band, width: rect.width, height: band))
    }
}

/// The feeding bottle's teat, closed so it can take a fill.
private struct BottleCapShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }
        var path = Path()
        path.move(to: p(0.36, 0.21))
        path.addCurve(to: p(0.64, 0.21), control1: p(0.38, 0.02), control2: p(0.62, 0.02))
        path.closeSubpath()
        return path
    }
}

/// A bubble standing in the drink: across (fraction of the width), up the
/// liquid column (fraction of the fill, so it stays under the surface) and
/// its radius (fraction of the height).
private struct BubbleSpot {
    let x: CGFloat
    let rise: CGFloat
    let radius: CGFloat

    /// The flute's three, climbing and shrinking: they say "bubbles" at 44 pt.
    static let flute: [BubbleSpot] = [
        BubbleSpot(x: 0.44, rise: 0.28, radius: 0.030),
        BubbleSpot(x: 0.57, rise: 0.54, radius: 0.022),
        BubbleSpot(x: 0.48, rise: 0.78, radius: 0.015),
    ]
    /// Six small ones in a beer, from a fixed table so every glass agrees.
    static let beer: [BubbleSpot] = [
        BubbleSpot(x: 0.38, rise: 0.12, radius: 0.020),
        BubbleSpot(x: 0.55, rise: 0.26, radius: 0.015),
        BubbleSpot(x: 0.46, rise: 0.42, radius: 0.025),
        BubbleSpot(x: 0.61, rise: 0.57, radius: 0.018),
        BubbleSpot(x: 0.41, rise: 0.70, radius: 0.015),
        BubbleSpot(x: 0.53, rise: 0.82, radius: 0.020),
    ]
}

/// Static bubbles in the drink. Deliberately still: a repeating animation in
/// every feed row is a battery bill, and sizes climbing the glass already read
/// as rising.
private struct BubblesShape: Shape {
    let glass: GlassShape
    var level: Double
    let spots: [BubbleSpot]
    var animatableData: Double {
        get { level }
        set { level = newValue }
    }
    func path(in rect: CGRect) -> Path {
        guard level > 0.2 else { return Path() }
        let surface = DrinkGlassGeometry.surfaceY(glass, level: level, in: rect)
        let bottom = DrinkGlassGeometry.cavity(glass, in: rect).maxY
        let column = bottom - surface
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

/// Internal: the 3D hero glass (`DrinkGlass3DView`) revolves the same
/// silhouettes, so the two drawings never disagree on a shape.
enum DrinkGlassGeometry {
    /// Width of the drawing box as a fraction of its height: a pint is stocky, a
    /// flute is a sliver, a martini is wide at the rim.
    static func widthRatio(_ glass: GlassShape) -> CGFloat {
        switch glass {
        case .vaasje: return 0.42        // the 25 cl Dutch bar glass, a hand high
        case .fluitje: return 0.40       // the tall slim one, on a stem
        case .pint: return 0.62
        case .stein: return 0.78          // the handle rides outside the body
        case .chalice: return 0.66
        case .tulp: return 0.62           // Duvel tulip: bulb, waist, flared lip
        case .bolleke: return 0.62        // round bowl on a short stem
        case .teku: return 0.60           // angular craft-beer bowl
        case .tulip: return 0.62
        case .wine: return 0.52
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
        case .vaasje: return (0.205, 0.97)  // shorter than the fluitje beside it
        case .fluitje: return (0.03, 0.76)
        case .pint: return (0.03, 0.96)
        case .stein: return (0.05, 0.95)
        case .chalice: return (0.05, 0.55)
        case .tulp: return (0.03, 0.62)
        case .bolleke: return (0.10, 0.60)
        case .teku: return (0.03, 0.62)
        case .tulip: return (0.03, 0.96)
        case .wine: return (0.04, 0.56)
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
        case .vaasje:
            // Vaasje: 13 cm high, 6.6 cm across the rim and 5.2 at the foot,
            // a gentle taper on a thick base. Same numbers as the render
            // (tools/render/glasses.py SHAPES["vaasje"]).
            path.move(to: p(0.04, 0.205, rect))
            path.addLine(to: p(0.96, 0.205, rect))
            path.addLine(to: p(0.87, 0.90, rect))
            path.addQuadCurve(to: p(0.78, 0.97, rect), control: p(0.865, 0.97, rect))
            path.addLine(to: p(0.22, 0.97, rect))
            path.addQuadCurve(to: p(0.13, 0.90, rect), control: p(0.135, 0.97, rect))
            path.closeSubpath()
        case .fluitje:
            // Fluitje as Gijs drew the beer glass: a tall slender bowl on a
            // short stem, widest under the middle, the rim a touch narrower.
            path.move(to: p(0.13, 0.03, rect))
            path.addLine(to: p(0.87, 0.03, rect))
            path.addCurve(to: p(0.91, 0.42, rect), control1: p(0.91, 0.18, rect), control2: p(0.93, 0.32, rect))
            path.addCurve(to: p(0.56, 0.76, rect), control1: p(0.90, 0.58, rect), control2: p(0.70, 0.70, rect))
            path.addQuadCurve(to: p(0.44, 0.76, rect), control: p(0.50, 0.79, rect))
            path.addCurve(to: p(0.09, 0.42, rect), control1: p(0.30, 0.70, rect), control2: p(0.10, 0.58, rect))
            path.addCurve(to: p(0.13, 0.03, rect), control1: p(0.07, 0.32, rect), control2: p(0.09, 0.18, rect))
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
            // The Guinness pint: a rim a touch narrower than the bulge under
            // it, a long inward curve to a slim lower body on a rounded base.
            // Same numbers as tools/render/shapes.py SHAPES["tulip"].
            path.move(to: p(0.11, 0.03, rect))
            path.addLine(to: p(0.89, 0.03, rect))
            path.addCurve(to: p(0.925, 0.22, rect), control1: p(0.92, 0.08, rect), control2: p(0.935, 0.14, rect))
            path.addLine(to: p(0.80, 0.90, rect))
            path.addQuadCurve(to: p(0.72, 0.96, rect), control: p(0.79, 0.96, rect))
            path.addLine(to: p(0.28, 0.96, rect))
            path.addQuadCurve(to: p(0.20, 0.90, rect), control: p(0.21, 0.96, rect))
            path.addLine(to: p(0.075, 0.22, rect))
            path.addCurve(to: p(0.11, 0.03, rect), control1: p(0.065, 0.14, rect), control2: p(0.08, 0.08, rect))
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
        case .tulp:
            // Tulp: the Duvel glass. Flared lip, a waist, a bulb, then down to
            // the stem. Same numbers as tools/render/glasses.py SHAPES["tulp"].
            path.move(to: p(0.10, 0.03, rect))
            path.addLine(to: p(0.90, 0.03, rect))
            path.addCurve(to: p(0.87, 0.16, rect), control1: p(0.87, 0.09, rect), control2: p(0.86, 0.12, rect))
            path.addCurve(to: p(0.96, 0.36, rect), control1: p(0.89, 0.22, rect), control2: p(0.96, 0.28, rect))
            path.addCurve(to: p(0.50, 0.62, rect), control1: p(0.96, 0.50, rect), control2: p(0.76, 0.62, rect))
            path.addCurve(to: p(0.04, 0.36, rect), control1: p(0.24, 0.62, rect), control2: p(0.04, 0.50, rect))
            path.addCurve(to: p(0.13, 0.16, rect), control1: p(0.04, 0.28, rect), control2: p(0.11, 0.22, rect))
            path.addCurve(to: p(0.10, 0.03, rect), control1: p(0.14, 0.12, rect), control2: p(0.13, 0.09, rect))
            path.closeSubpath()
        case .bolleke:
            // Bolleke: a round bowl, nearly a sphere, on a short stem.
            path.move(to: p(0.10, 0.10, rect))
            path.addLine(to: p(0.90, 0.10, rect))
            path.addCurve(to: p(0.97, 0.32, rect), control1: p(0.95, 0.16, rect), control2: p(0.97, 0.24, rect))
            path.addCurve(to: p(0.50, 0.60, rect), control1: p(0.97, 0.48, rect), control2: p(0.76, 0.60, rect))
            path.addCurve(to: p(0.03, 0.32, rect), control1: p(0.24, 0.60, rect), control2: p(0.03, 0.48, rect))
            path.addCurve(to: p(0.10, 0.10, rect), control1: p(0.03, 0.24, rect), control2: p(0.05, 0.16, rect))
            path.closeSubpath()
        case .teku:
            // Teku: straight lines only. A flared lip, a wide shoulder, a cone
            // down to the stem.
            path.move(to: p(0.10, 0.03, rect))
            path.addLine(to: p(0.90, 0.03, rect))
            path.addLine(to: p(0.86, 0.12, rect))
            path.addLine(to: p(0.97, 0.40, rect))
            path.addLine(to: p(0.52, 0.62, rect))
            path.addLine(to: p(0.48, 0.62, rect))
            path.addLine(to: p(0.03, 0.40, rect))
            path.addLine(to: p(0.14, 0.12, rect))
            path.closeSubpath()
        case .wine:
            // Wine as Gijs drew it: a tall egg, the rim a shade narrower than the belly.
            path.move(to: p(0.12, 0.04, rect))
            path.addCurve(to: p(0.05, 0.30, rect), control1: p(0.11, 0.14, rect), control2: p(0.05, 0.22, rect))
            path.addCurve(to: p(0.50, 0.56, rect), control1: p(0.05, 0.46, rect), control2: p(0.26, 0.56, rect))
            path.addCurve(to: p(0.95, 0.30, rect), control1: p(0.74, 0.56, rect), control2: p(0.95, 0.46, rect))
            path.addCurve(to: p(0.88, 0.04, rect), control1: p(0.95, 0.22, rect), control2: p(0.89, 0.14, rect))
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
            // Feeding bottle: a narrow neck, a rounded shoulder, a straight
            // body on a rounded base. Same profile as the Cycles render
            // (tools/render/glasses.py SHAPES["bottle"]). The collar and teat
            // are decoration above it (see `decorationPath`), so the milk
            // never climbs into the teat.
            path.move(to: p(0.26, 0.30, rect))
            path.addLine(to: p(0.74, 0.30, rect))
            path.addLine(to: p(0.74, 0.35, rect))
            path.addCurve(to: p(0.86, 0.48, rect),
                          control1: p(0.74, 0.41, rect), control2: p(0.86, 0.40, rect))
            path.addLine(to: p(0.86, 0.88, rect))
            path.addQuadCurve(to: p(0.76, 0.97, rect), control: p(0.86, 0.97, rect))
            path.addLine(to: p(0.24, 0.97, rect))
            path.addQuadCurve(to: p(0.14, 0.88, rect), control: p(0.14, 0.97, rect))
            path.addLine(to: p(0.14, 0.48, rect))
            path.addCurve(to: p(0.26, 0.35, rect),
                          control1: p(0.14, 0.40, rect), control2: p(0.26, 0.41, rect))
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
        case .vaasje, .pint, .tulip, .tumbler, .weizen, .highball:
            break // nothing under the glass
        case .stein:
            // The handle: a squared-off C hung off the mug's right wall, the
            // one drink whose decoration sits beside the glass, not under it.
            path.move(to: p(0.64, 0.24, rect))
            path.addLine(to: p(0.86, 0.30, rect))
            path.addQuadCurve(to: p(0.92, 0.46, rect), control: p(0.93, 0.36, rect))
            path.addQuadCurve(to: p(0.84, 0.62, rect), control: p(0.91, 0.58, rect))
            path.addLine(to: p(0.64, 0.70, rect))
        case .chalice, .wine, .flute, .martini, .tulp, .bolleke, .teku, .fluitje:
            if let stem = stem(glass) {
                addStem(&path, in: rect, top: stem.top, halfWidth: stem.halfWidth,
                        footWidth: stem.footWidth, footY: stem.footY)
            }
        case .bottle:
            // Collar: the screw ring, wider than the neck it sits over.
            path.move(to: p(0.21, 0.345, rect))
            path.addLine(to: p(0.21, 0.264, rect))
            path.addLine(to: p(0.79, 0.264, rect))
            path.addLine(to: p(0.79, 0.345, rect))
            // Teat: a bell-shaped skirt rising out of the collar to a short nipple.
            path.move(to: p(0.27, 0.264, rect))
            path.addCurve(to: p(0.43, 0.15, rect),
                          control1: p(0.29, 0.20, rect), control2: p(0.38, 0.17, rect))
            path.addCurve(to: p(0.57, 0.15, rect),
                          control1: p(0.43, 0.06, rect), control2: p(0.57, 0.06, rect))
            path.addCurve(to: p(0.73, 0.264, rect),
                          control1: p(0.62, 0.17, rect), control2: p(0.71, 0.20, rect))
            // Measuring ticks down the left wall: at 44 pt they are what say
            // "baby bottle" rather than "jar with a lid".
            for y in [0.55, 0.65, 0.75, 0.85] as [CGFloat] {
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

    /// The stemmed glasses' stem and foot, in the unit box: where the stem
    /// leaves the bowl, half its width, the foot's width and its height.
    static func stem(_ glass: GlassShape) -> (top: CGFloat, halfWidth: CGFloat, footWidth: CGFloat, footY: CGFloat)? {
        switch glass {
        case .chalice: return (0.55, 0.055, 0.46, 0.94)
        case .tulp: return (0.62, 0.040, 0.50, 0.94)
        case .bolleke: return (0.60, 0.045, 0.50, 0.94)
        case .teku: return (0.62, 0.035, 0.50, 0.94)
        case .wine: return (0.56, 0.035, 0.56, 0.94)
        case .fluitje: return (0.76, 0.030, 0.46, 0.94)
        case .flute: return (0.56, 0.055, 0.66, 0.94)
        case .martini: return (0.50, 0.030, 0.44, 0.94)
        case .vaasje, .pint, .stein, .tulip, .tumbler, .bottle, .weizen, .shot, .highball: return nil
        }
    }

    /// For the 3D glass: the bowl's outer radius at 48 heights, top to bottom,
    /// in units of the glass height with y up (0 at the foot of the box).
    /// Sampled from the 2D silhouette itself: per height, the leftmost and
    /// rightmost of 96 points across the box that fall inside `bowlPath`.
    /// 4,608 hit tests, once per shape per launch, then cached.
    @MainActor
    static func profile(_ glass: GlassShape) -> [(y: CGFloat, r: CGFloat)] {
        if let cached = profileCache[glass] { return cached }
        let ratio = widthRatio(glass)
        let path = bowlPath(glass, in: CGRect(x: 0, y: 0, width: ratio, height: 1))
        let span = bowl(glass)
        let rows = 48, columns = 96
        var profile: [(y: CGFloat, r: CGFloat)] = []
        profile.reserveCapacity(rows)
        for row in 0..<rows {
            // Just inside the span: a row exactly on the rim hits nothing.
            let t = CGFloat(row) / CGFloat(rows - 1)
            let y = span.top + 0.004 + (span.bottom - span.top - 0.008) * t
            var left: CGFloat?
            var right: CGFloat?
            for column in 0..<columns {
                let x = ratio * (CGFloat(column) + 0.5) / CGFloat(columns)
                if path.contains(CGPoint(x: x, y: y)) {
                    if left == nil { left = x }
                    right = x
                }
            }
            var radius: CGFloat = 0
            if let left, let right {
                // Half a sample on each side: the edge is between samples.
                radius = (right - left) / 2 + ratio / CGFloat(columns * 2)
            }
            profile.append((y: 1 - y, r: radius))
        }
        profileCache[glass] = profile
        return profile
    }

    @MainActor private static var profileCache: [GlassShape: [(y: CGFloat, r: CGFloat)]] = [:]

    /// The right end of the rim, where a full head runs over: x and y in
    /// the unit box.
    static func rimRight(_ glass: GlassShape) -> (x: CGFloat, y: CGFloat) {
        switch glass {
        case .vaasje: return (0.96, 0.205)
        case .fluitje: return (0.87, 0.03)
        case .pint: return (0.87, 0.03)
        case .stein: return (0.64, 0.05)
        case .chalice: return (0.95, 0.04)
        case .tulp: return (0.90, 0.03)
        case .bolleke: return (0.90, 0.10)
        case .teku: return (0.90, 0.03)
        case .tulip: return (0.89, 0.03)
        case .wine: return (0.88, 0.04)
        case .flute: return (0.80, 0.03)
        case .martini: return (0.97, 0.06)
        case .tumbler: return (0.87, 0.42)
        case .bottle: return (0.74, 0.30)
        case .weizen: return (0.86, 0.02)
        case .shot: return (0.88, 0.52)
        case .highball: return (0.90, 0.03)
        }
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
    typealias RGB = (CGFloat, CGFloat, CGFloat)

    /// The liquid as tuned (DESIGN.md `liquid-*`).
    static func liquid(_ liquid: Liquid) -> Color { base[liquid] ?? .clear }
    /// The top of the liquid and the meniscus: 12 % toward white.
    static func liquidTop(_ liquid: Liquid) -> Color { top[liquid] ?? .clear }
    /// The bottom of the liquid: 15 % toward black, so it has depth.
    static func liquidBottom(_ liquid: Liquid) -> Color { bottom[liquid] ?? .clear }

    /// Amber-family drinks sit on the amber wash of the hero disc and the
    /// feed circle; their outline goes to 65 % so the glass still separates.
    static func isAmberLike(_ liquid: Liquid) -> Bool {
        switch liquid {
        case .amber, .copper, .blond, .gold: return true
        case .hazy, .special, .stout, .red, .white, .rose, .orange, .bubbles,
             .whisky, .clear, .green, .cola, .water, .milk: return false
        }
    }

    /// Still wines get the stronger meniscus: the curve is what says "glass of".
    static func isWine(_ liquid: Liquid) -> Bool {
        switch liquid {
        case .red, .white, .rose, .orange: return true
        case .amber, .copper, .hazy, .blond, .special, .stout, .bubbles,
             .whisky, .clear, .gold, .green, .cola, .water, .milk: return false
        }
    }

    /// Dark enough to read as a hole without a lighter ring at the surface.
    static func isDark(_ liquid: Liquid) -> Bool {
        switch liquid {
        case .stout, .cola: return true
        case .amber, .copper, .hazy, .blond, .special, .red, .white, .rose,
             .orange, .bubbles, .whisky, .clear, .gold, .green, .water, .milk: return false
        }
    }

    /// The glass itself (`glass-body`): darker at both walls than in the
    /// middle, the right wall a touch darker than the left, so it reads as a
    /// lit cylinder.
    static var glassBody: LinearGradient {
        LinearGradient(colors: [Color.primary.opacity(0.10),
                                Color.primary.opacity(0.03),
                                Color.primary.opacity(0.12)],
                       startPoint: .leading, endPoint: .trailing)
    }

    /// The head: cream rather than pure white, so it reads on both grounds.
    static let foam = paired(light: (0.99, 0.98, 0.94), dark: (0.94, 0.92, 0.87), mix: 0)

    /// For SceneKit, which wants fixed colours: the liquid in one scheme,
    /// optionally moved toward white (`mix` > 0) or black (< 0).
    static func uiLiquid(_ liquid: Liquid, dark: Bool, mix: CGFloat = 0) -> UIColor {
        let pair = rgb(liquid)
        let c = shade(dark ? pair.dark : pair.light, mix: mix)
        return UIColor(red: c.0, green: c.1, blue: c.2, alpha: 1)
    }

    static func uiFoam(dark: Bool) -> UIColor {
        dark ? UIColor(red: 0.94, green: 0.92, blue: 0.87, alpha: 1)
             : UIColor(red: 0.99, green: 0.98, blue: 0.94, alpha: 1)
    }

    private static func shade(_ c: RGB, mix: CGFloat) -> RGB {
        func one(_ v: CGFloat) -> CGFloat { mix >= 0 ? v + (1 - v) * mix : v * (1 + mix) }
        return (one(c.0), one(c.1), one(c.2))
    }

    /// Light and dark values per liquid. Amber is the house accent
    /// (`Theme.accent`), repeated here so it can be shaded like the rest.
    private static func rgb(_ liquid: Liquid) -> (light: RGB, dark: RGB) {
        switch liquid {
        case .amber: return ((0.90, 0.54, 0.00), (1.00, 0.655, 0.20))
        // Copper: an ale, a shade deeper than the house pils.
        case .copper: return ((0.80, 0.46, 0.05), (0.91, 0.58, 0.14))
        // Cloudy pale straw: a witbier is the one beer you cannot see through.
        case .hazy: return ((0.93, 0.86, 0.58), (0.95, 0.89, 0.64))
        // Pale gold, lighter than the house amber.
        case .blond: return ((0.95, 0.78, 0.30), (0.97, 0.83, 0.40))
        // Deep amber: a dubbel, a tripel or a bock.
        case .special: return ((0.55, 0.22, 0.03), (0.72, 0.33, 0.08))
        // Near-black with a red cast, so it is a drink and not a hole.
        case .stout: return ((0.16, 0.09, 0.06), (0.24, 0.14, 0.09))
        // Burgundy, lifted in dark mode.
        case .red: return ((0.45, 0.08, 0.19), (0.62, 0.13, 0.27))
        // Pale straw.
        case .white: return ((0.94, 0.90, 0.66), (0.95, 0.92, 0.72))
        // Pink.
        case .rose: return ((0.93, 0.62, 0.66), (0.95, 0.68, 0.72))
        // Orange wine and the spritz: deeper and redder than the house amber,
        // so it never reads as a pils in dark mode.
        case .orange: return ((0.90, 0.45, 0.15), (0.94, 0.52, 0.22))
        // Pale gold.
        case .bubbles: return ((0.93, 0.82, 0.50), (0.96, 0.87, 0.58))
        // Caramel.
        case .whisky: return ((0.74, 0.44, 0.11), (0.85, 0.54, 0.18))
        // Gin, vodka, jenever: a cool tint just strong enough that a full
        // glass does not look empty.
        case .clear: return ((0.78, 0.86, 0.92), (0.70, 0.78, 0.86))
        // Tequila and the margarita.
        case .gold: return ((0.90, 0.74, 0.36), (0.94, 0.80, 0.44))
        // Pale green.
        case .green: return ((0.60, 0.81, 0.56), (0.66, 0.87, 0.62))
        // Dark brown, lifted in dark mode like the stout.
        case .cola: return ((0.24, 0.12, 0.06), (0.34, 0.18, 0.10))
        // Pale blue: water has to be some colour or the glass reads as empty.
        case .water: return ((0.70, 0.84, 0.95), (0.62, 0.76, 0.90))
        // Warm milk white: a touch warmer than the foam, so a full bottle does
        // not read as the head of a beer.
        case .milk: return ((0.96, 0.94, 0.88), (0.92, 0.90, 0.84))
        }
    }

    /// Built once: a feed of ten glasses asks for these every minute.
    private static let base: [Liquid: Color] = table(mix: 0)
    private static let top: [Liquid: Color] = table(mix: 0.12)
    private static let bottom: [Liquid: Color] = table(mix: -0.15)

    private static func table(mix: CGFloat) -> [Liquid: Color] {
        Dictionary(uniqueKeysWithValues: Liquid.allCases.map { liquid in
            let pair = rgb(liquid)
            return (liquid, paired(light: pair.light, dark: pair.dark, mix: mix))
        })
    }

    /// A scheme-aware colour; `mix` > 0 moves it toward white, < 0 toward black.
    private static func paired(light: RGB, dark: RGB, mix: CGFloat) -> Color {
        // Shaded up front, so the provider captures two plain tuples.
        let lit = shade(light, mix: mix)
        let dim = shade(dark, mix: mix)
        return Color(UIColor { trait in
            let rgb = trait.userInterfaceStyle == .dark ? dim : lit
            return UIColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1)
        })
    }
}

// MARK: - Previews

/// Every drink, family by family, at 0, 0.5 and 1, on the amber wash they
/// sit on in the app.
private struct GlassPreviewGrid: View {
    let size: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(DrinkFamily.pickable, id: \.self) { family in
                    Text(family.label).font(.caption.weight(.semibold))
                    ScrollView(.horizontal) {
                        HStack(alignment: .bottom, spacing: 8) {
                            ForEach(DrinkCatalog.drinks(in: family)) { drink in
                                ForEach([0.0, 0.5, 1.0], id: \.self) { level in
                                    DrinkGlassView(drink: drink, level: level, size: size)
                                        .frame(width: size * 1.3, height: size * 1.3)
                                        .background(Theme.accentSoft, in: Circle())
                                }
                            }
                        }
                    }
                }
            }
            .padding()
        }
    }
}

#Preview("72 pt, light") { GlassPreviewGrid(size: 72) }
#Preview("72 pt, dark") { GlassPreviewGrid(size: 72).preferredColorScheme(.dark) }
#Preview("44 pt, light") { GlassPreviewGrid(size: 44) }
#Preview("44 pt, dark") { GlassPreviewGrid(size: 44).preferredColorScheme(.dark) }
