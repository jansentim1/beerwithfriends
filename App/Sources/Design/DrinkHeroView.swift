import BeerKit
import SwiftUI

// COMPILE-PARKED (1.0.6): no Xcode on this machine. Written against iOS 17 SDK
// APIs; the `ios-build` workflow is the first compiler to see it.

/// The hero of Home since drinks came in families (1.0.6): one big glass on an
/// amber disc instead of a row of ten (Tim, 2026-12-19: "een grote ronde
/// afbeelding van een glas. Begin bij bier. Vanaf dat glas kan je omhoog of
/// omlaag swipen naar verschillende soorten bier. Als je naar rechts swipet ga
/// je naar wijn").
///
/// Two axes, both on the disc: left and right page the families (beer, wine,
/// spirits, cocktails, shots, zero), up and down walk the drinks inside one.
/// Swiping up brings the next drink in from below, the way a list scrolls. The
/// ends clamp; nothing wraps, so the end of a list feels like one.
///
/// A tap pours the glass and hands it to `onPick`, which in Home opens the
/// camera, exactly as a glass in the old row did. The glass STAYS full through
/// that and then drains with the drink, because `currentDrink` / `currentLevel`
/// follow the row that arrives in the feed (Tim: "the pour animation should not
/// then clear, but it should also prevent someone from spamming the button").
/// If the round never happens (a cancelled camera) the caller bumps
/// `pourReset` and the glass settles back down.
///
/// `isLocked` is the spam half of that sentence: for the minute after a drink,
/// a tap logs nothing. It fires a warning haptic, shakes the disc, and calls
/// `onLockedTap` so the caller can say why in its caption.
///
/// Only the disc claims drags. The labels, dots and the "All drinks" button
/// under it leave vertical drags to the feed, and the sheet behind
/// `onShowAll` is the full list for VoiceOver, for discovery, and for when a
/// swipe is the wrong tool.
struct DrinkHeroView: View {
    /// The drink last picked (tapped here or chosen in the sheet). Setting it
    /// from outside shows that drink and pours it, which is how a pick in the
    /// All drinks sheet reads as the same gesture as a tap on the disc.
    @Binding var selected: Drink?
    var isBusy: Bool = false
    /// What the user is drinking right now (their latest own row in the feed);
    /// nil when they have nothing on the go.
    var currentDrink: Drink?
    /// Live fill of `currentDrink`: 1.0 the moment it is logged, draining over
    /// its 15 minutes. Ignored when `currentDrink` is nil.
    var currentLevel: Double = 0
    /// True while the one-minute cooldown after the last drink is running.
    var isLocked: Bool = false
    /// Bump this when the round a tap started is over (photo taken, or camera
    /// cancelled) and the local pour is dropped.
    var pourReset: Int = 0
    let onPick: (Drink) -> Void
    /// Called instead of `onPick` when the locked disc is tapped.
    var onLockedTap: () -> Void = {}
    /// The "All drinks" button.
    var onShowAll: () -> Void = {}

    /// The family you were last on. The drink per family lives under
    /// `lastDrink.<family>`; those keys are spelled at runtime, so they go
    /// through `UserDefaults` directly (the same store `AppStorage` uses).
    @AppStorage("lastFamily") private var lastFamily = DrinkFamily.beer.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The drink on the disc. Not the same as `selected`: swiping browses,
    /// only a tap (or the sheet) picks.
    @State private var shown: Drink = DrinkHeroView.restoredDrink()
    /// Which edge the next glass slides in from; nil crossfades (a drink
    /// chosen in the sheet has no direction).
    @State private var arrival: Edge?
    /// The glass just tapped. A bridge only: it holds the glass full from the
    /// tap until the round it started ends, and the parent owns the level again
    /// from there.
    @State private var poured: Drink?
    @State private var shakes = 0
    /// The finger's travel during a swipe, so the glass leans the way it is
    /// being pushed before it commits. Springs back on release.
    @GestureState(resetTransaction: Transaction(animation: Theme.quick))
    private var drag: CGSize = .zero

    /// The disc tops out at 240 pt: big enough to be the screen's subject,
    /// small enough that the first feed row still shows on a small iPhone.
    private static let maxDiscDiameter: CGFloat = 240
    /// A swipe commits past this many points (or a flick headed past them).
    private static let swipeThreshold: CGFloat = 40

    var body: some View {
        let family = shown.family
        let drinks = DrinkCatalog.drinks(in: family)
        let index = drinks.firstIndex(of: shown) ?? 0

        VStack(spacing: 12) {
            // Home's row insets are 16 pt a side, so the disc is
            // min(screen width - 32, 240) as DESIGN.md has it.
            disc(drinks: drinks, index: index)

            // The disc button already says all of this to VoiceOver.
            VStack(spacing: 4) {
                Text(shown.label)
                    .font(Theme.displayTitle2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Eyebrow(text: "\(family.label) · \(index + 1) of \(drinks.count)")
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)

            familyDots(current: family)
                .accessibilityHidden(true)

            HStack {
                Button {
                    Haptics.light()
                    onShowAll()
                } label: {
                    Text("All drinks")
                }
                .buttonStyle(PillButtonStyle(emphasis: .tinted))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityHint("Every drink, family by family")
                .accessibilityIdentifier("home.allDrinks")
                Spacer(minLength: 0)
            }
        }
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
        // A pick from the sheet: show it and pour it, as a tap here would.
        .onChange(of: selected) { _, picked in
            guard let picked else { return }
            if picked != shown { show(picked, arriving: nil) }
            if picked != poured {
                withAnimation(reduceMotion ? Theme.quick : Theme.pour) { poured = picked }
            }
        }
    }

    // MARK: - Disc

    private func disc(drinks: [Drink], index: Int) -> some View {
        let level = displayLevel(for: shown)
        return Button {
            pick(shown)
        } label: {
            ZStack {
                Circle()
                    .fill(Theme.accentSoft)
                GeometryReader { proxy in
                    let diameter = min(proxy.size.width, proxy.size.height)
                    let centre = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                    ZStack {
                        // Keyed by drink, so a change is a swap with a
                        // transition rather than one glass morphing. The id
                        // and transition sit outermost: the positioned view
                        // fills the disc, so a move carries the glass clean out
                        // of the circle before the next one lands.
                        DrinkGlassView(drink: shown, level: level, size: diameter * 0.62)
                            .offset(lean)
                            .position(x: centre.x, y: centre.y)
                            .id(shown.id)
                            .transition(glassTransition)

                        // The affordance: more drinks above or below. Hidden
                        // at the ends so the arrow never promises nothing.
                        Image(systemName: "chevron.up")
                            .font(.system(size: diameter * 0.07, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .position(x: centre.x, y: diameter * 0.09)
                            .opacity(index > 0 ? 1 : 0)
                        Image(systemName: "chevron.down")
                            .font(.system(size: diameter * 0.07, weight: .semibold))
                            .foregroundStyle(.tertiary)
                            .position(x: centre.x, y: diameter * 0.91)
                            .opacity(index < drinks.count - 1 ? 1 : 0)
                    }
                }
                // A glass sliding in or out stays inside the disc.
                .clipShape(Circle())
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: Self.maxDiscDiameter)
            .contentShape(Circle())
            .frame(maxWidth: .infinity)
        }
        // Plain: the disc IS the button, no system tint or dimming on top of it.
        .buttonStyle(.plain)
        // Only an upload disables the tap. A locked disc stays tappable on
        // purpose: the tap is what tells you why nothing happened.
        .disabled(isBusy)
        .opacity(isBusy ? 0.5 : 1)
        .animation(Theme.quick, value: isBusy)
        .lockedShake(trigger: shakes)
        // High priority: once a drag passes its minimum distance the tap is
        // cancelled, so a swipe that ends inside the disc never pours.
        .highPriorityGesture(swipe)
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
    }

    /// Six dots, one per family, the current one in amber: where you are on
    /// the horizontal axis.
    private func familyDots(current: DrinkFamily) -> some View {
        HStack(spacing: 8) {
            ForEach(DrinkFamily.allCases, id: \.self) { family in
                Circle()
                    .fill(family == current ? Theme.accent : Color.secondary.opacity(0.3))
                    .frame(width: 7, height: 7)
            }
        }
        .animation(Theme.quick, value: current)
    }

    // MARK: - Motion

    /// Up and down slide vertically, families slide sideways, the outgoing
    /// glass leaving by the opposite edge. Reduce Motion, and a drink chosen in
    /// the sheet, crossfade instead.
    private var glassTransition: AnyTransition {
        guard !reduceMotion, let arrival else { return .opacity }
        return .asymmetric(
            insertion: .move(edge: arrival).combined(with: .opacity),
            removal: .move(edge: Self.opposite(arrival)).combined(with: .opacity)
        )
    }

    private static func opposite(_ edge: Edge) -> Edge {
        switch edge {
        case .top: return .bottom
        case .bottom: return .top
        case .leading: return .trailing
        case .trailing: return .leading
        }
    }

    /// A quarter of the finger's travel along the axis it is moving on, capped,
    /// so the glass follows without leaving the disc. None under Reduce Motion.
    private var lean: CGSize {
        guard !reduceMotion else { return .zero }
        let cap: CGFloat = 24
        if abs(drag.width) > abs(drag.height) {
            return CGSize(width: min(max(drag.width * 0.25, -cap), cap), height: 0)
        }
        return CGSize(width: 0, height: min(max(drag.height * 0.25, -cap), cap))
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24)
            .updating($drag) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                // The predicted end counts a short quick flick as a swipe; one
                // step per gesture either way.
                let travel = value.predictedEndTranslation
                let threshold = Self.swipeThreshold
                if abs(travel.width) > abs(travel.height) {
                    // Finger to the left brings the next family in from the
                    // right, as a page does.
                    if travel.width < -threshold {
                        stepFamily(by: 1)
                    } else if travel.width > threshold {
                        stepFamily(by: -1)
                    }
                } else {
                    if travel.height < -threshold {
                        stepDrink(by: 1)
                    } else if travel.height > threshold {
                        stepDrink(by: -1)
                    }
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
        Haptics.light()
        show(Self.remembered(in: families[target]), arriving: delta > 0 ? .trailing : .leading)
    }

    /// Swaps the glass on the disc. The edge is set a beat before the swap:
    /// the outgoing glass takes its removal transition from the last render it
    /// was part of, so setting both at once would send it out the old way.
    private func show(_ drink: Drink, arriving edge: Edge?) {
        guard drink != shown else { return }
        arrival = edge
        remember(drink)
        Task { @MainActor in
            withAnimation(reduceMotion ? Theme.quick : Theme.spring) { shown = drink }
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
            return
        }
        Haptics.success()
        remember(drink)
        // The pour is the visible half of the gesture: the glass fills and
        // STAYS full while `onPick` runs the other half (in Home: the camera,
        // whose photo is what logs the drink and pins the glass through
        // `currentDrink`). Poured before `selected` is set, so the sheet path
        // in `onChange(of: selected)` sees it done and leaves it.
        withAnimation(reduceMotion ? Theme.quick : Theme.pour) { poured = drink }
        selected = drink
        onPick(drink)
    }

    // MARK: - Memory

    private func remember(_ drink: Drink) {
        UserDefaults.standard.set(drink.id, forKey: Self.key(drink.family))
        lastFamily = drink.family.rawValue
    }

    private static func key(_ family: DrinkFamily) -> String {
        "lastDrink.\(family.rawValue)"
    }

    /// The drink last shown in a family, or its first one.
    private static func remembered(in family: DrinkFamily) -> Drink {
        if let id = UserDefaults.standard.string(forKey: key(family)),
           let drink = DrinkCatalog.drink(id: id),
           drink.family == family, drink.inPicker {
            return drink
        }
        return DrinkCatalog.first(in: family)
    }

    /// Where the disc starts: the family you were last on, at the drink you
    /// were last on there. A phone coming from the row (1.0.5 and before) has
    /// only the row's `lastDrink`, an id in the catalogue, so it starts on that.
    /// A first launch starts on beer, at the pils (Tim: "Begin bij bier").
    private static func restoredDrink() -> Drink {
        let defaults = UserDefaults.standard
        if let raw = defaults.string(forKey: "lastFamily"), let family = DrinkFamily(rawValue: raw) {
            return remembered(in: family)
        }
        if let id = defaults.string(forKey: "lastDrink"),
           let drink = DrinkCatalog.drink(id: id), drink.inPicker {
            return drink
        }
        return DrinkCatalog.default
    }
}

// MARK: - Previews

#Preview("Hero") {
    List {
        DrinkHeroView(selected: .constant(nil), onPick: { _ in })
            .listRowSeparator(.hidden)
        DrinkHeroView(
            selected: .constant(nil),
            currentDrink: DrinkCatalog.default,
            currentLevel: 0.6,
            isLocked: true,
            onPick: { _ in }
        )
    }
    .listStyle(.plain)
}
