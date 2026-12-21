import SwiftUI
import UIKit

// The PubDates visual system. Durable decisions live in docs/design/direction.md and
// (after the finish review) DESIGN.md. Everything here is semantic and scheme-aware.

enum Theme {
    // MARK: Colour

    // Gijs's green (WhatsApp mockup, 2026-12-21), taken over one to one. One
    // scheme: the app is dark green by day and by night, so the system label
    // colours are forced light at the root (`.preferredColorScheme(.dark)`).
    private static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xff) / 255, green: Double((hex >> 8) & 0xff) / 255, blue: Double(hex & 0xff) / 255)
    }
    /// The yellow of the mockup's pin, dots and active family: the fill accent.
    static let accent = rgb(0xEFC54D)
    /// Ink on the yellow: the deep green-black of the coaster's name.
    static let onAccent = rgb(0x25362E)
    /// Yellow as a word or glyph on the green.
    static let accentInk = rgb(0xF6D36B)
    /// The quiet pill behind secondary actions ("Tap to pour · swipe for more").
    static let accentSoft = rgb(0x365C4D)
    /// Cards on the ground.
    static let surface = rgb(0x1D4A3A)
    /// The ground: the dark green behind everything.
    static let ground = rgb(0x143A2D)
    /// Round header buttons and the badge frame fill.
    static let chrome = rgb(0x316F58)
    /// The badge's outline and the light round chevron buttons.
    static let mint = rgb(0x98C1B1)
    static let mintInk = rgb(0x325648)
    /// The floating tab bar and its active square.
    static let tabBar = rgb(0x245E48)
    static let tabActive = rgb(0x1B4636)
    /// Text on green.
    static let label = rgb(0xF2FFFB)
    static let labelSecondary = rgb(0xBFE3D7)
    static let pill = rgb(0x365C4D)
    /// The coaster: cream mat, dashed ring, paper centre, the printed words.
    static let cream = rgb(0xF2E8CF)
    static let coasterRing = rgb(0xDFCFB5)
    static let paper = rgb(0xFBF8F1)
    static let coasterInk = rgb(0x8B7555)
    /// Pin labels on the map card.
    static let pinLabel = rgb(0xEAFFFB)
    static let pinInk = rgb(0x25362E)
    /// The sketched map: its ground, the light green streets, a square block.
    static let mapGround = rgb(0x16402F)
    static let mapStreet = rgb(0x2B6B53)
    static let mapBlock = rgb(0x235A46)

    // MARK: Shape

    static let heroRadius: CGFloat = 20
    static let cardRadius: CGFloat = 16
    static let chipRadius: CGFloat = 12

    // MARK: Type

    /// Rounded display faces on text styles, so they follow Dynamic Type.
    static let displayLarge: Font = .system(.largeTitle, design: .rounded, weight: .bold)
    static let displayTitle: Font = .system(.title, design: .rounded, weight: .bold)
    static let displayTitle2: Font = .system(.title2, design: .rounded, weight: .bold)
    static let heroLabel: Font = .system(.title3, design: .rounded, weight: .bold)
    /// Pour sweep timing for the hero button (ease-out-quint-ish).
    static let pour: Animation = .timingCurve(0.22, 1, 0.36, 1, duration: 0.35)

    /// UIKit: rounded bold font for navigation bar large titles (set once at launch).
    static func roundedUIFont(textStyle: UIFont.TextStyle, weight: UIFont.Weight = .bold) -> UIFont {
        let base = UIFont.preferredFont(forTextStyle: textStyle)
        let descriptor = base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor
        return UIFont(descriptor: descriptor.addingAttributes([.traits: [UIFontDescriptor.TraitKey.weight: weight]]), size: base.pointSize)
    }

    /// Call from the AppDelegate: large titles and inline titles in SF Rounded.
    static func installNavigationBarAppearance() {
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor(ground)
        appearance.shadowColor = .clear
        let ink = UIColor(label)
        appearance.largeTitleTextAttributes = [.font: roundedUIFont(textStyle: .largeTitle), .foregroundColor: ink]
        appearance.titleTextAttributes = [.font: roundedUIFont(textStyle: .headline, weight: .semibold), .foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
    }

    // MARK: Motion

    static let spring: Animation = .spring(response: 0.42, dampingFraction: 0.78)
    static let quick: Animation = .easeOut(duration: 0.18)
}

// MARK: - Haptics

enum Haptics {
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func light() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func medium() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
}

// MARK: - Button styles

/// The hero action: full-width, amber, rounded, presses down slightly.
/// Signature interaction: bump `pour` on every tap and the button "fills like a
/// pint" (a bottom-to-top highlight sweep, 350 ms; Reduce Motion: a brief flash).
/// `isBusy` keeps a steady highlight while a photo uploads.
struct HeroButtonStyle: ButtonStyle {
    var pour = 0
    var isBusy = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var sweep: CGFloat = 0      // 0 → 1 fill height fraction
    @State private var sweepOpacity: Double = 0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.heroLabel)
            .foregroundStyle(Theme.onAccent)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous)
                    .fill(Theme.accent)
                    .overlay {
                        GeometryReader { proxy in
                            RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous)
                                .fill(.white.opacity(0.28))
                                .mask(alignment: .bottom) {
                                    Rectangle().frame(height: proxy.size.height * (reduceMotion ? 1 : sweep))
                                }
                                .opacity(isBusy ? 1 : sweepOpacity)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Theme.heroRadius, style: .continuous))
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
            .animation(Theme.quick, value: isBusy)
            .onChange(of: pour) { _, _ in runPour() }
    }

    private func runPour() {
        sweep = 0
        sweepOpacity = 1
        withAnimation(reduceMotion ? Theme.quick : Theme.pour) { sweep = 1 }
        withAnimation(.easeOut(duration: 0.25).delay(reduceMotion ? 0.15 : 0.35)) { sweepOpacity = 0 }
    }
}

/// Round secondary action next to the hero (camera).
struct RoundIconButtonStyle: ButtonStyle {
    var size: CGFloat = 64
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.36, weight: .semibold))
            .foregroundStyle(Theme.accentInk)
            .frame(width: size, height: size)
            .background(Theme.accentSoft, in: Circle())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
}

/// Pill for secondary actions and reactions (cheers, "view once").
struct PillButtonStyle: ButtonStyle {
    enum Emphasis { case filled, tinted, quiet }
    var emphasis: Emphasis = .tinted

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)   // a pill never wraps
            .foregroundStyle(foreground)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(background, in: Capsule())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
    private var foreground: Color {
        switch emphasis {
        case .filled: return Theme.onAccent
        case .tinted: return Theme.accentInk
        case .quiet: return .secondary
        }
    }
    private var background: Color {
        switch emphasis {
        case .filled: return Theme.accent
        case .tinted: return Theme.accentSoft
        case .quiet: return Color(.tertiarySystemFill)
        }
    }
}

// MARK: - Components

/// Initials on an amber-tinted circle. No photos of people in this app, only beers.
struct AvatarView: View {
    let name: String
    var size: CGFloat = 48

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
            .foregroundStyle(Theme.accentInk)
            .frame(width: size, height: size)
            .background(Theme.accentSoft, in: Circle())
            .accessibilityHidden(true)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let letters = parts.compactMap { $0.first.map(String.init) }
        return letters.isEmpty ? "🍺" : letters.joined().uppercased()
    }
}

/// Quiet status pill (e.g. "seen").
struct StatusPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)   // a pill never wraps
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .frame(minHeight: 28)
            .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

/// Section label used above groups in the feed and lists.
struct Eyebrow: View {
    let text: String
    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(0.6)
            .foregroundStyle(.secondary)
    }
}
