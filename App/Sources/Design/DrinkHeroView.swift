import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6 polish): no Xcode on this machine. Written against iOS
// 17 SDK APIs; the `ios-build` workflow is the first compiler to see it.

/// The hero of Home since drinks came in families (1.0.6): one big glass on an
/// amber disc instead of a row of ten (Tim, 2026-12-19: "een grote ronde
/// afbeelding van een glas. Begin bij bier. Vanaf dat glas kan je omhoog of
/// omlaag swipen naar verschillende soorten bier. Als je naar rechts swipet ga
/// je naar wijn").
///
/// Two axes on the disc: left and right page the families (beer, wine,
/// spirits, cocktails, shots, zero), up and down walk the drinks inside one.
/// Swiping up brings the next drink in from below, the way a list scrolls. The
/// ends clamp; nothing wraps. The chevrons on the disc and the family strip
/// under it do the same with a tap, for anyone who never swipes.
///
/// A tap on the glass pours it and hands it to `onPick`, which in Home opens
/// the camera. The glass STAYS full through that and then drains with the
/// drink, because `currentDrink` / `currentLevel` follow the row that arrives
/// in the feed (Tim: "the pour animation should not then clear, but it should
/// also prevent someone from spamming the button"). If the round never happens
/// (a cancelled camera) the caller bumps `pourReset` and the glass settles.
///
/// `isLocked` is the spam half of that sentence: for the minute after a drink,
/// a tap logs nothing. It fires a warning haptic, shakes the disc, says why to
/// VoiceOver, and calls `onLockedTap` so the caller can say why in its caption.
///
/// Motion (Tim, 2026-12-19: "voeg coolere animaties toe"): springs at damping
/// 0.8 or more, nothing loops, and under Reduce Motion every effect is the
/// 180 ms crossfade of `Theme.quick`.
struct DrinkHeroView: View {
    /// The drink last picked (tapped here or chosen in the sheet). A change
    /// from outside only SHOWS that drink; pouring it is `pickCount`'s job, so
    /// a locked pick in the sheet can still move the disc without pouring.
    @Binding var selected: Drink?
    /// The drink on the disc. Owned by Home so the All drinks sheet can tick
    /// it. Not the same as `selected`: swiping browses, only a pick picks.
    @Binding var shown: Drink
    var isBusy: Bool = false
    /// What the user is drinking right now (their latest own row in the feed);
    /// nil when they have nothing on the go.
    var currentDrink: Drink?
    /// Live fill of `currentDrink`: 1.0 the moment it is logged, draining over
    /// its 15 minutes. Ignored when `currentDrink` is nil.
    var currentLevel: Double = 0
    /// True while the one-minute cooldown after the last drink is running.
    var isLocked: Bool = false
    /// Bump this when the round a pick started is over (photo taken, or camera
    /// cancelled) and the local pour is dropped.
    var pourReset: Int = 0
    /// Bump this after setting `selected` from outside (the All drinks sheet)
    /// to pour that drink exactly as a tap would. A counter, so picking the
    /// drink that is already selected still pours.
    var pickCount: Int = 0
    /// Home measures the screen: min((width - 32) * 0.56, 240), 192 pt on a
    /// 375 pt phone, so the first feed row stays in the first viewport.
    var discDiameter: CGFloat = 192
    let onPick: (Drink) -> Void
    /// Called instead of `onPick` when the locked disc is tapped.
    var onLockedTap: () -> Void = {}
    /// The "All drinks" button.
    var onShowAll: () -> Void = {}

    /// Whether an up or down drag on the disc changes the drink. Tim asked for
    /// it; the design review feared it fights the feed scroll. The device test
    /// decides. On: the disc claims every drag that starts on it (high
    /// priority), and a clearly vertical one steps the drink. Off: the drag
    /// rides alongside the List (simultaneous), so a vertical drag on the disc
    /// scrolls the feed, and only left and right still page the families; up
    /// and down are the chevrons, VoiceOver and the sheet.
    static let verticalSwipe = true

    /// The family last picked from. The drink per family lives under
    /// `lastDrink.<family>`; those keys are spelled at runtime, so they go
    /// through `UserDefaults` directly (the same store `AppStorage` uses).
    @AppStorage("lastFamily") private var lastFamily = DrinkFamily.beer.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var strip
    @State private var didRestore = false
    /// Which edge the next glass comes in from; nil crossfades (a drink
    /// chosen in the sheet has no direction).
    @State private var arrival: Edge?
    /// The glass just picked. A bridge only: it holds the glass full from the
    /// pick until the round it started ends, and the parent owns the level
    /// again from there.
    @State private var poured: Drink?
    @State private var shakes = 0
    /// Bumped with every pour: plays the settle, the head and the wash flash.
    @State private var pourBeat = 0
    /// Bumped when a drag lets go without committing: the glass rocks back
    /// past straight once, like liquid settling.
    @State private var releaseBeat = 0
    @State private var releaseTilt: Double = 0
    /// True from the moment a drag passes its minimum distance until just
    /// after it ends, so the pour button ignores the touch-up of a swipe.
    @State private var isSwiping = false
    /// The finger's travel during a drag, so the glass leans the way it is
    /// pushed before it commits.
    @GestureState(resetTransaction: Transaction(animation: .spring(response: 0.3, dampingFraction: 0.85)))
    private var drag: CGSize = .zero

    /// A horizontal drag commits past this many points (or a flick headed
    /// past them); a vertical one needs more, so a scroll is not misread.
    private static let horizontalThreshold: CGFloat = 40
    private static let verticalThreshold: CGFloat = 60
    /// The dominant axis must beat the other by this factor; anything more
    /// diagonal does nothing.
    private static let axisRatio: CGFloat = 1.5
    /// The glass swap: quick and settled, no overshoot.
    private static let swapSpring: Animation = .spring(response: 0.28, dampingFraction: 0.86)

    var body: some View {
        let family = shown.family
        let drinks = DrinkCatalog.drinks(in: family)
        let index = drinks.firstIndex(of: shown) ?? 0

        VStack(spacing: 0) {
            disc(drinks: drinks, index: index)
                .frame(maxWidth: .infinity)

            // The disc button already says this to VoiceOver.
            Text(shown.label)
                .font(Theme.heroLabel)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.top, 8)
                .accessibilityHidden(true)

            familyStrip(current: family)
                .padding(.top, 10)
                // The disc's "Next family" / "Previous family" actions and the
                // sheet cover this for VoiceOver; six more stops would only
                // repeat the value the disc already reads.
                .accessibilityHidden(true)

            Button {
                Haptics.light()
                onShowAll()
            } label: {
                Text("All drinks")
            }
            .buttonStyle(PillButtonStyle(emphasis: .quiet))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityHint("Every drink, family by family")
            .accessibilityIdentifier("home.allDrinks")
            .padding(.top, 4)
        }
        .onAppear(perform: restoreOnce)
        // The optimistic row has landed: the parent's level owns the glass from
        // here, so drop the local bridge rather than keep a glass pinned full.
        .onChange(of: currentDrink) { _, _ in
            poured = nil
        }
        // Same hand-back, said explicitly by the parent: needed when the round
        // ends without changing `currentDrink` (a cancelled camera, or a second
        // glass of what you were already drinking).
        .onChange(of: pourReset) { _, _ in
            withAnimation(reduceMotion ? Theme.quick : Theme.pour) { poured = nil }
        }
        // Picked elsewhere: show it. Never pours (a locked pick lands here too).
        .onChange(of: selected) { _, picked in
            guard let picked else { return }
            show(picked, arriving: nil)
        }
        // Picked in the sheet and not locked: show it, then pour it.
        .onChange(of: pickCount) { _, _ in
            guard let picked = selected else { return }
            show(picked, arriving: nil)
            remember(picked)
            pour(picked)
        }
    }

    // MARK: - Disc

    private func disc(drinks: [Drink], index: Int) -> some View {
        let diameter = discDiameter
        let level = displayLevel(for: shown)
        let transition = glassTransition(distance: diameter * 0.75)
        // The pour beat's peaks, flattened under Reduce Motion to a short
        // wash flash only.
        let settleScale: CGFloat = reduceMotion ? 1 : 1.04
        let headPeak: CGFloat = reduceMotion ? 1 : 1.5
        let flashIn = reduceMotion ? 0.06 : 0.12
        let flashOut = reduceMotion ? 0.12 : 0.24
        let tilt = releaseTilt

        return Button {
            guard !isSwiping else { return }
            pick(shown)
        } label: {
            KeyframeAnimator(initialValue: PourBeat(), trigger: pourBeat) { beat in
                ZStack {
                    Circle()
                        .fill(Theme.accentSoft)
                    // The wash brightens once with the pour, then lets go.
                    Circle()
                        .fill(Theme.accent)
                        .opacity(beat.flash)
                    // Keyed by drink, so a change is a swap with a transition
                    // rather than one glass morphing.
                    DrinkGlassView(drink: shown, level: level, size: diameter * 0.62,
                                   headBoost: beat.headBoost)
                        .scaleEffect(beat.scale, anchor: .bottom)
                        .keyframeAnimator(initialValue: 0.0, trigger: releaseBeat) { glass, angle in
                            glass.rotationEffect(.degrees(angle), anchor: .bottom)
                        } keyframes: { _ in
                            KeyframeTrack {
                                CubicKeyframe(tilt, duration: 0.12)
                                CubicKeyframe(0, duration: 0.28)
                            }
                        }
                        .offset(lean)
                        .id(shown.id)
                        .transition(transition)
                }
                .frame(width: diameter, height: diameter)
                // A glass sliding in or out stays inside the disc.
                .clipShape(Circle())
            } keyframes: { _ in
                // Settle: the glass sits up a touch as it fills, then lands.
                KeyframeTrack(\.scale) {
                    CubicKeyframe(settleScale, duration: 0.12)
                    CubicKeyframe(1, duration: 0.18)
                }
                // The head foams up half again for the first 200 ms.
                KeyframeTrack(\.headBoost) {
                    CubicKeyframe(headPeak, duration: 0.06)
                    LinearKeyframe(headPeak, duration: 0.14)
                    CubicKeyframe(1, duration: 0.20)
                }
                KeyframeTrack(\.flash) {
                    CubicKeyframe(0.35, duration: flashIn)
                    CubicKeyframe(0, duration: flashOut)
                }
            }
            .contentShape(Circle())
        }
        // Plain: the disc IS the button, no system tint or dimming on top of it.
        .buttonStyle(.plain)
        // Only an upload disables the tap. A locked disc stays tappable on
        // purpose: the tap is what tells you why nothing happened.
        .disabled(isBusy)
        // `home.log` is the identifier the screenshot UI test taps.
        .accessibilityIdentifier("home.log")
        .accessibilityLabel("I'm having \(shown.pushPhrase)")
        .accessibilityValue("\(shown.family.label), \(index + 1) of \(drinks.count)")
        // Says what happens, and a photo is not optional: the camera is next.
        .accessibilityHint(isLocked ? "Locked for a minute after logging" : "Pours the glass, then opens the camera")
        // Swipe up and down with VoiceOver walks the family, like the finger does.
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: stepDrink(by: 1)
            case .decrement: stepDrink(by: -1)
            @unknown default: break
            }
        }
        .accessibilityAction(named: "Next family") { stepFamily(by: 1) }
        .accessibilityAction(named: "Previous family") { stepFamily(by: -1) }
        // Real buttons, outside the pour button: more drinks above or below.
        // Hidden at the ends so an arrow never promises nothing.
        .overlay(alignment: .top) {
            chevron("chevron.up", enabled: index > 0) { stepDrink(by: -1) }
        }
        .overlay(alignment: .bottom) {
            chevron("chevron.down", enabled: index < drinks.count - 1) { stepDrink(by: 1) }
        }
        .opacity(isBusy ? 0.5 : 1)
        .animation(Theme.quick, value: isBusy)
        .lockedShake(trigger: shakes)
        // Exactly one of the two is live (see `verticalSwipe`): high priority
        // cancels the pour once a drag passes its minimum distance and keeps
        // the List from scrolling; simultaneous lets the List have it.
        .highPriorityGesture(swipe, including: Self.verticalSwipe ? .all : .subviews)
        .simultaneousGesture(swipe, including: Self.verticalSwipe ? .subviews : .all)
    }

    private func chevron(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: discDiameter * 0.07, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.secondary)
        .opacity(enabled ? 1 : 0)
        .disabled(!enabled)
        // The disc's adjustable action is the VoiceOver way up and down.
        .accessibilityHidden(true)
    }

    // MARK: - Family strip

    /// The six family names across the width, the current one in amber with
    /// a 2 pt underline that slides to the next word as the family changes.
    /// A tap jumps straight there.
    private func familyStrip(current: DrinkFamily) -> some View {
        ViewThatFits(in: .horizontal) {
            familyRow(DrinkFamily.allCases, current: current)
            // Large Dynamic Type: two rows of three rather than a truncation.
            VStack(spacing: 0) {
                familyRow(Array(DrinkFamily.allCases.prefix(3)), current: current)
                familyRow(Array(DrinkFamily.allCases.suffix(3)), current: current)
            }
        }
    }

    private func familyRow(_ families: [DrinkFamily], current: DrinkFamily) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(families.enumerated()), id: \.element) { offset, family in
                if offset > 0 { Spacer(minLength: 4) }
                Button {
                    jump(to: family)
                } label: {
                    Text(family.label)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(family == current ? Theme.accentInk : Color.secondary)
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) {
                            if family == current {
                                Capsule()
                                    .fill(Theme.accent)
                                    .frame(height: 2)
                                    .matchedGeometryEffect(id: "familyUnderline", in: strip)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Motion

    /// Slide, scale from 0.88 and a 6 degree tilt toward the direction of
    /// travel, landing straight; the outgoing glass leaves the opposite way
    /// with the reverse tilt. One modifier, so the three move as one.
    /// Reduce Motion, and a drink chosen in the sheet, crossfade instead.
    private func glassTransition(distance: CGFloat) -> AnyTransition {
        guard !reduceMotion, let arrival else { return .opacity }
        let from: CGSize
        let tilt: Double
        switch arrival {
        case .bottom: from = CGSize(width: 0, height: distance); tilt = -6
        case .top: from = CGSize(width: 0, height: -distance); tilt = 6
        case .trailing: from = CGSize(width: distance, height: 0); tilt = -6
        case .leading: from = CGSize(width: -distance, height: 0); tilt = 6
        }
        let away = CGSize(width: -from.width, height: -from.height)
        return .asymmetric(
            insertion: .modifier(active: GlassSwap(offset: from, scale: 0.88, angle: tilt, opacity: 0),
                                 identity: .resting),
            removal: .modifier(active: GlassSwap(offset: away, scale: 0.88, angle: -tilt, opacity: 0),
                               identity: .resting)
        )
    }

    /// The drag axis that counts: the dominant one by `axisRatio`, and the
    /// vertical one only while `verticalSwipe` is on. Nil is "too diagonal".
    private static func axis(of travel: CGSize) -> Axis? {
        if abs(travel.width) > abs(travel.height) * axisRatio { return .horizontal }
        if verticalSwipe, abs(travel.height) > abs(travel.width) * axisRatio { return .vertical }
        return nil
    }

    /// A quarter of the finger's travel along the axis that would commit,
    /// capped, so the glass follows without leaving the disc. None under
    /// Reduce Motion.
    private var lean: CGSize {
        guard !reduceMotion else { return .zero }
        let cap: CGFloat = 24
        switch Self.axis(of: drag) {
        case .horizontal: return CGSize(width: min(max(drag.width * 0.25, -cap), cap), height: 0)
        case .vertical: return CGSize(width: 0, height: min(max(drag.height * 0.25, -cap), cap))
        case nil: return .zero
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .updating($drag) { value, state, _ in
                state = value.translation
            }
            .onChanged { _ in
                if !isSwiping { isSwiping = true }
            }
            .onEnded { value in
                // Let the pour button's touch-up pass first, then re-arm it.
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(150))
                    isSwiping = false
                }
                let travel = value.translation
                // The predicted end counts a short quick flick as a swipe; one
                // step per gesture either way.
                let flick = value.predictedEndTranslation
                switch Self.axis(of: travel) {
                case .some(.horizontal) where abs(flick.width) > Self.horizontalThreshold:
                    // Finger to the left brings the next family in from the
                    // right, as a page does.
                    stepFamily(by: flick.width < 0 ? 1 : -1)
                case .some(.vertical) where abs(flick.height) > Self.verticalThreshold:
                    stepDrink(by: flick.height < 0 ? 1 : -1)
                default:
                    // No step: the glass rocks back past straight once.
                    guard !reduceMotion, Self.axis(of: travel) == .horizontal else { return }
                    releaseTilt = travel.width > 0 ? -2 : 2
                    releaseBeat += 1
                }
            }
    }

    private func stepDrink(by delta: Int) {
        let drinks = DrinkCatalog.drinks(in: shown.family)
        guard let index = drinks.firstIndex(of: shown) else { return }
        let target = index + delta
        guard drinks.indices.contains(target) else { return }
        Haptics.light()
        show(drinks[target], arriving: delta > 0 ? .bottom : .top)
    }

    private func stepFamily(by delta: Int) {
        let families = DrinkFamily.allCases
        guard let index = families.firstIndex(of: shown.family) else { return }
        let target = index + delta
        guard families.indices.contains(target) else { return }
        jump(to: families[target])
    }

    /// To another family, at the drink you last picked there (or its first).
    /// Slides from the side the family sits on in the strip.
    private func jump(to family: DrinkFamily) {
        let families = DrinkFamily.allCases
        guard family != shown.family,
              let from = families.firstIndex(of: shown.family),
              let to = families.firstIndex(of: family) else { return }
        Haptics.light()
        show(Self.remembered(in: family), arriving: to > from ? .trailing : .leading)
    }

    /// Swaps the glass on the disc. The edge is set a beat before the swap:
    /// the outgoing glass takes its removal transition from the last render it
    /// was part of, so setting both at once would send it out the old way.
    private func show(_ drink: Drink, arriving edge: Edge?) {
        guard drink != shown else { return }
        arrival = edge
        Task { @MainActor in
            withAnimation(reduceMotion ? Theme.quick : Self.swapSpring) { shown = drink }
        }
    }

    // MARK: - Pour

    /// The pour wins while it stands, so tapping another of what you are
    /// already drinking still fills the glass to the brim; then the parent's
    /// live level takes over: the drink you are on drains, any other is empty
    /// (Tim, 2026-09-11: "all glasses should be empty unless filled").
    private func displayLevel(for drink: Drink) -> Double {
        if drink == poured { return 1 }
        if drink == currentDrink { return currentLevel }
        return 0
    }

    private func pick(_ drink: Drink) {
        // Anti-spam: one drink a minute. Nothing is logged and nothing is
        // remembered as your pick; the disc just shakes back at you.
        if isLocked {
            Haptics.warning()
            shakes += 1
            onLockedTap()
            // The shake and the amber caption are both visual.
            UIAccessibility.post(notification: .announcement, argument: "Locked for a minute after logging")
            return
        }
        Haptics.success()
        remember(drink)
        pour(drink)
        selected = drink
        onPick(drink)
    }

    /// The visible half of a pick: the glass fills and STAYS full while
    /// `onPick` runs the other half (in Home: the camera, whose photo is what
    /// logs the drink and pins the glass through `currentDrink`).
    private func pour(_ drink: Drink) {
        withAnimation(reduceMotion ? Theme.quick : Theme.pour) { poured = drink }
        pourBeat += 1
    }

    // MARK: - Memory

    /// Only a pick is remembered, never a browse: the disc comes back to what
    /// you drank last, in each family.
    private func remember(_ drink: Drink) {
        UserDefaults.standard.set(drink.id, forKey: Self.key(drink.family))
        lastFamily = drink.family.rawValue
    }

    private static func key(_ family: DrinkFamily) -> String {
        "lastDrink.\(family.rawValue)"
    }

    /// The drink last picked in a family, or its first one.
    private static func remembered(in family: DrinkFamily) -> Drink {
        if let id = UserDefaults.standard.string(forKey: key(family)),
           let drink = DrinkCatalog.drink(id: id),
           drink.family == family, drink.inPicker {
            return drink
        }
        return DrinkCatalog.first(in: family)
    }

    /// Once per hero: if Home still holds the default, move the disc to the
    /// drink you picked last. A phone coming from the row (1.0.5 and before)
    /// has only the row's `lastDrink`, an id in the catalogue, so it starts on
    /// that. A first launch stays on beer, at the pils (Tim: "Begin bij bier").
    private func restoreOnce() {
        guard !didRestore else { return }
        didRestore = true
        guard shown == DrinkCatalog.default else { return }
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "lastFamily"), let family = DrinkFamily(rawValue: raw) {
            shown = Self.remembered(in: family)
        } else if let id = defaults.string(forKey: "lastDrink"),
                  let drink = DrinkCatalog.drink(id: id), drink.inPicker {
            shown = drink
        }
    }
}

// MARK: - Animation values

/// One pour's worth of motion, played by `KeyframeAnimator` on `pourBeat`.
private struct PourBeat {
    var scale: CGFloat = 1
    var headBoost: CGFloat = 1
    var flash: Double = 0
}

/// The glass swap's three moves in one modifier, so `.modifier(active:identity:)`
/// animates them together.
private struct GlassSwap: ViewModifier {
    var offset: CGSize
    var scale: CGFloat
    var angle: Double
    var opacity: Double

    static let resting = GlassSwap(offset: .zero, scale: 1, angle: 0, opacity: 1)

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: .bottom)
            .rotationEffect(.degrees(angle), anchor: .bottom)
            .offset(offset)
            .opacity(opacity)
    }
}

// MARK: - Previews

#Preview("Hero") {
    List {
        DrinkHeroView(selected: .constant(nil), shown: .constant(DrinkCatalog.default), onPick: { _ in })
            .listRowSeparator(.hidden)
        DrinkHeroView(
            selected: .constant(nil),
            shown: .constant(DrinkCatalog.first(in: .wine)),
            currentDrink: DrinkCatalog.first(in: .wine),
            currentLevel: 0.6,
            isLocked: true,
            onPick: { _ in }
        )
    }
    .listStyle(.plain)
}
