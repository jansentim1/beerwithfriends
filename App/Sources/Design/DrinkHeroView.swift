import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.6, paging rebuild): no Xcode on this machine. Written
// against iOS 17 SDK APIs; the `ios-build` workflow is the first compiler to
// see it.

/// The hero of Home since drinks came in families (1.0.6): one big glass on a
/// disc instead of a row of ten (Tim, 2026-12-19: "een grote ronde
/// afbeelding van een glas. Begin bij bier. Vanaf dat glas kan je omhoog of
/// omlaag swipen naar verschillende soorten bier. Als je naar rechts swipet ga
/// je naar wijn").
///
/// The swiping is two nested paging scroll views, so UIKit arbitrates the
/// touches rather than a hand-rolled drag (Tim, after the first device test:
/// "je moet ook kunnen swipen naar beneden om de verschillende per categorie te
/// kiezen"). Across: one page per family (beer, wine, spirits, cocktails,
/// shots). Inside each: one vertical page per drink. Perpendicular
/// nesting is the standard idiom. The vertical pages also sit inside Home's
/// vertical List, the same axis: the inner scroll view takes the drag first
/// and hands the rest to the List once it reaches its first or last drink,
/// so a drag on the disc changes drink and a drag anywhere else scrolls the
/// feed. The chevrons, the family strip, VoiceOver and the All drinks sheet do
/// the same moves without a swipe.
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
/// Motion and colour (Tim: "voeg coolere animaties toe", "geluid bij
/// inschenken en meer kleur in de animatie"): a pour settles the glass, foams
/// the head, washes the disc in the drink's own colour and sends a few drops
/// of it up the glass, with a sound. All one-shot, nothing loops, and under
/// Reduce Motion each is a 180 ms crossfade or nothing.
struct DrinkHeroView: View {
    /// The drink last picked (tapped here or chosen in the sheet). A change
    /// from outside only SHOWS that drink; pouring it is `pickCount`'s job, so
    /// a locked pick in the sheet can still move the disc without pouring.
    @Binding var selected: Drink?
    /// The drink on the disc. Owned by Home so the All drinks sheet can tick
    /// it; Home seeds it with `restoredDrink()`. Follows the scroll positions.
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

    /// Whether a finger can page the drinks up and down. Tim wants it; the
    /// device test decides whether it fights the feed. Off: the vertical
    /// scroll views are disabled, a vertical drag on the disc scrolls the
    /// feed, and the chevrons, VoiceOver and the sheet are the way through a
    /// family. Families still page left and right either way.
    static let verticalSwipe = true

    /// The family last picked from. The drink per family lives under
    /// `lastDrink.<family>`; those keys are spelled at runtime, so they go
    /// through `UserDefaults` directly (the same store `AppStorage` uses).
    @AppStorage("lastFamily") private var lastFamily = DrinkFamily.beer.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var strip
    /// The family page in view (`DrinkFamily.rawValue`). Seeded from the last
    /// pick so the first frame is already on it.
    @State private var familyPosition: String? = DrinkHeroView.restoredDrink().family.rawValue
    /// The drink page in view, per family (`Drink.id`). Each family keeps its
    /// own, so paging away and back lands where you left it.
    @State private var drinkPositions: [DrinkFamily: String] = DrinkHeroView.initialPositions()
    /// The glass just picked. A bridge only: it holds the glass full from the
    /// pick until the round it started ends, and the parent owns the level
    /// again from there.
    @State private var poured: Drink?
    @State private var shakes = 0
    /// Bumped with every pour: plays the settle, the head, the colour wash
    /// and the drops. `beatDrinkID` says which page plays the glass half.
    @State private var pourBeat = 0
    @State private var beatDrinkID: String?
    /// The colour the disc washes to on the last pour.
    @State private var pourLiquid: Liquid = .amber

    /// The pour: 2.2 s floor to rim (a shot 1.7 s); the sound (2.8 s) runs on
    /// under the camera, which opens 0.2 s after the glass is full. Was 1.4 s,
    /// 2.2 s, then 3.2 s (Tim and Gijs, 2026-12-23: "langzamer vullen"; Tim,
    /// 2026-12-24, once Reduce Motion was found to have hidden every change:
    /// 3.2 s "nu vind ik 'm weer iets te langzaam"), then 2.6 s (with the
    /// linear frame blend of build 91: "glas mag wat sneller vullen", and "het
    /// schenkgeluid mag doorgaan als camera al open is"). `pourDuration` is
    /// the longest; HomeView waits per drink.
    static let pourDuration: Double = 2.2
    static func pourDuration(for drink: Drink) -> Double {
        drink.family == .shots ? 1.7 : pourDuration
    }
    /// A near-steady rise that eases only into the brim: half full at half
    /// time, nine tenths at 80 %. The earlier curves front-loaded the pour
    /// ((0.2, 0.9) put nine tenths in the first fifth; (0.35, 0.25) still had
    /// three quarters by 60 %), so the glass looked full long before the sound ended.
    static let pourCurve: UnitCurve = .bezier(startControlPoint: UnitPoint(x: 0.4, y: 0.38),
                                              endControlPoint: UnitPoint(x: 0.75, y: 1.0))
    /// The tall head sinking to the normal one after the pour.
    static let settleDuration: Double = 1.8

    /// Programmatic moves (chevrons, strip, sheet): quick and settled.
    private static let moveSpring: Animation = .spring(response: 0.28, dampingFraction: 0.86)

    var body: some View {
        let family = shown.family
        let drinks = DrinkCatalog.drinks(in: family)
        let index = drinks.firstIndex(of: shown) ?? 0

        VStack(spacing: 0) {
            // The coaster, with the up/down steps and the position in the
            // family down its right side, as in the mockup.
            disc(drinks: drinks, index: index)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .trailing) {
                    VStack(spacing: 6) {
                        chevron("chevron.up", enabled: index > 0) { stepDrink(by: -1) }
                        VStack(spacing: 5) {
                            ForEach(0..<max(drinks.count, 1), id: \.self) { i in
                                Capsule()
                                    .fill(Theme.accent.opacity(i == index ? 1 : 0.55))
                                    .frame(width: i == index ? 4 : 5, height: i == index ? 16 : 5)
                            }
                        }
                        .animation(reduceMotion ? nil : Self.moveSpring, value: index)
                        chevron("chevron.down", enabled: index < drinks.count - 1) { stepDrink(by: 1) }
                    }
                    .padding(.trailing, 2)
                    .accessibilityHidden(true)
                }

            // The name, with the family arrows either side, and where you are
            // in the family under it. The disc element already says this to VoiceOver.
            HStack(spacing: 12) {
                Button { stepFamily(by: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(ChromeButtonStyle(size: 44, fill: Theme.mint, ink: Theme.mintInk))
                    .accessibilityHidden(true)
                VStack(spacing: 2) {
                    Text(shown.label)
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.label)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("\(family.label) · \(index + 1) / \(drinks.count)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.labelSecondary)
                }
                .frame(maxWidth: .infinity)
                Button { stepFamily(by: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(ChromeButtonStyle(size: 44, fill: Theme.mint, ink: Theme.mintInk))
                    .accessibilityHidden(true)
            }
            .padding(.top, 18)
            .padding(.horizontal, 4)
            .accessibilityHidden(true)
        }
        // Home seeds `shown` from the same memory as the positions, so this
        // only matters when a caller (a preview) hands in something else.
        .onAppear { syncPositions(to: shown, animated: false) }
        // A finger paged the families: the disc shows that family's page.
        .onChange(of: familyPosition) { _, raw in
            guard let raw, let paged = DrinkFamily(rawValue: raw), paged != shown.family else { return }
            let drink = drinkPositions[paged].flatMap(DrinkCatalog.drink(id:)) ?? DrinkCatalog.first(in: paged)
            Haptics.light()
            shown = drink
        }
        // A finger paged the drinks in the family on the disc.
        .onChange(of: drinkPositions) { _, positions in
            guard let id = positions[shown.family], id != shown.id,
                  let drink = DrinkCatalog.drink(id: id) else { return }
            Haptics.light()
            shown = drink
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
        // Picked elsewhere: show it. Never pours (a locked pick lands here too).
        .onChange(of: selected) { _, picked in
            guard let picked else { return }
            move(to: picked)
        }
        // Picked in the sheet and not locked: show it, then pour it.
        .onChange(of: pickCount) { _, _ in
            guard let picked = selected else { return }
            move(to: picked)
            remember(picked)
            pour(picked)
        }
    }

    // MARK: - Disc

    private func disc(drinks: [Drink], index: Int) -> some View {
        let diameter = discDiameter
        // The wash builds over the whole pour and lets go after it.
        let washIn = Self.pourDuration
        let washOut = 0.6

        return ZStack {
            // The cream beer mat of Gijs's mockup: words round the edge, a
            // dashed ring, a paper centre the glass stands on.
            CoasterBackground(diameter: diameter)
            // The pour glows the plate in the drink's own colour from inside,
            // then lets go: a red wine pours red, a stout pours dark.
            Circle()
                .fill(DrinkGlassPalette.liquid(pourLiquid))
                .keyframeAnimator(initialValue: 0.0, trigger: pourBeat) { wash, opacity in
                    wash.opacity(opacity)
                } keyframes: { _ in
                    KeyframeTrack {
                        CubicKeyframe(0.22, duration: washIn)
                        CubicKeyframe(0, duration: washOut)
                    }
                }

            ScrollView(.horizontal) {
                LazyHStack(spacing: 0) {
                    ForEach(DrinkFamily.pickable, id: \.self) { family in
                        familyPage(family, diameter: diameter)
                            .id(family.rawValue)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $familyPosition, anchor: .center)
            .scrollIndicators(.hidden)
            .frame(width: diameter, height: diameter)
            // The glasses live on the paper centre (0.70 of the disc) and
            // leave and arrive through its edge: a page sliding in or out is
            // clipped just outside the paper, inside the dashed ring, so a
            // glass never crosses the lettered ring (Tim, 2026-12-24: "het
            // glas mag het witte vlak niet verlaten, nu gaat het door die
            // ring heen").
            .clipShape(Circle().inset(by: diameter * 0.14))

            if !reduceMotion {
                PourDrops(liquid: pourLiquid, diameter: diameter, trigger: pourBeat)
                    .allowsHitTesting(false)
            }

        }
        .frame(width: diameter, height: diameter)
        // Pages, wash and drops stay inside the disc; taps outside it do nothing.
        .clipShape(Circle())
        .contentShape(Circle())
        .shadow(color: .black.opacity(0.35), radius: diameter * 0.07, y: diameter * 0.04)
        // Only an upload disables the disc. A locked disc stays tappable on
        // purpose: the tap is what tells you why nothing happened.
        .disabled(isBusy)
        // One element for VoiceOver and for the UI test: `home.log`, tapped at
        // its centre (a page's tap) and swiped left (the family scroll view).
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("home.log")
        .accessibilityLabel("I'm having \(shown.pushPhrase)")
        .accessibilityValue("\(shown.family.label), \(index + 1) of \(drinks.count)")
        // Says what happens, and a photo is not optional: the camera is next.
        .accessibilityHint(isLocked ? "Locked for a minute after logging" : "Pours the glass, then opens the camera")
        .accessibilityAction { pick(shown) }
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
        .opacity(isBusy ? 0.5 : 1)
        .animation(Theme.quick, value: isBusy)
        .lockedShake(trigger: shakes)
    }

    /// One family: its drinks as vertical pages.
    private func familyPage(_ family: DrinkFamily, diameter: CGFloat) -> some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 0) {
                ForEach(DrinkCatalog.drinks(in: family)) { drink in
                    drinkPage(drink, diameter: diameter)
                        .id(drink.id)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: drinkPosition(family), anchor: .center)
        .scrollIndicators(.hidden)
        .scrollDisabled(!Self.verticalSwipe)
        .frame(width: diameter, height: diameter)
    }

    /// One drink: the glass, centred, tap to pour. Plays the settle and the
    /// foaming head when it is the page being poured.
    private func drinkPage(_ drink: Drink, diameter: CGFloat) -> some View {
        let settleScale: CGFloat = reduceMotion ? 1 : 1.04
        let headPeak: CGFloat = reduceMotion ? 1 : 1.5
        // The fill keeps its full length under Reduce Motion too (until
        // 2026-12-24 it was 0.18 s there: a glass full in the blink of an eye
        // with the sound still running, and the camera straight over it). A
        // rising level is a crossfade, not the movement that setting is for;
        // the settle, the foam, the stretch and the drops do stay off.
        let fill = Self.pourDuration(for: drink)
        let sink = reduceMotion ? 0.18 : Self.settleDuration
        // Only the poured page's trigger moves; -1 elsewhere.
        let trigger = beatDrinkID == drink.id ? pourBeat : -1

        return KeyframeAnimator(initialValue: PourBeat(), trigger: trigger) { beat in
            pageGlass(drink, diameter: diameter, beat: beat)
                .scaleEffect(beat.scale, anchor: .bottom)
                .frame(width: diameter, height: diameter)
        } keyframes: { _ in
            // The pour itself: floor to rim, fast at first, easing into the
            // brim like a real pour slowing as the glass fills.
            KeyframeTrack(\.reveal) {
                MoveKeyframe(0)
                LinearKeyframe(1, duration: fill, timingCurve: Self.pourCurve)
            }
            // Then the tall head sinks to the normal one.
            KeyframeTrack(\.settle) {
                MoveKeyframe(0)
                LinearKeyframe(0, duration: fill)
                LinearKeyframe(1, duration: sink, timingCurve: .easeOut)
            }
            // Settle: once full, the glass sits up a touch, then lands.
            KeyframeTrack(\.scale) {
                LinearKeyframe(1, duration: max(fill - 0.12, 0))
                CubicKeyframe(settleScale, duration: 0.12)
                CubicKeyframe(1, duration: 0.25)
            }
            // The head foams up half again as the glass reaches the brim.
            KeyframeTrack(\.headBoost) {
                LinearKeyframe(1, duration: max(fill - 0.2, 0))
                CubicKeyframe(headPeak, duration: 0.06)
                LinearKeyframe(headPeak, duration: 0.14)
                CubicKeyframe(1, duration: 0.20)
            }
        }
        .contentShape(Circle())
        .onTapGesture { pick(drink) }
    }

    /// The glass on a page, best first: the Cycles render when all six of
    /// its frames are in the bundle (its soft shadow is baked in), then the
    /// SceneKit glass if that flag is ever on again, else the drawn glass.
    /// The render's glass stands in the top 80 % of its frame (its shadow
    /// below), so it gets 0.80 of the disc to stand as tall as the drawn 0.62.
    /// During a pour the render reveals itself (`reveal`, then `settle`);
    /// the drawn glasses take the reveal as their level.
    @ViewBuilder
    private func pageGlass(_ drink: Drink, diameter: CGFloat, beat: PourBeat) -> some View {
        let level = displayLevel(for: drink)
        let drawnLevel = beat.reveal < 1 ? min(level, beat.reveal) : level
        if DrinkGlassImageView.available(drink) {
            DrinkGlassImageView(drink: drink, level: level, size: diameter * 0.74,
                                headBoost: beat.headBoost, reveal: beat.reveal, settle: beat.settle)
        } else if DrinkGlass3DView.enabled {
            DrinkGlass3DView(drink: drink, level: drawnLevel, size: diameter * 0.70, headBoost: beat.headBoost)
        } else {
            DrinkGlassView(drink: drink, level: drawnLevel, size: diameter * 0.62, headBoost: beat.headBoost)
        }
    }

    private func chevron(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: discDiameter * 0.07, weight: .semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.labelSecondary)
        .opacity(enabled ? 1 : 0.25)
        .disabled(!enabled)
        // The disc's adjustable action is the VoiceOver way up and down.
        .accessibilityHidden(true)
    }

    // MARK: - Family strip

    /// The five family names across the width, the current one in Amber Ink
    /// over a 2 pt underline in the colour of the drink on the disc, which
    /// slides to the next word as the family changes. A tap jumps straight there.
    private func familyStrip(current: DrinkFamily) -> some View {
        ViewThatFits(in: .horizontal) {
            familyRow(DrinkFamily.pickable, current: current)
            // Large Dynamic Type: two rows rather than a truncation.
            VStack(spacing: 0) {
                familyRow(Array(DrinkFamily.pickable.prefix(3)), current: current)
                familyRow(Array(DrinkFamily.pickable.dropFirst(3)), current: current)
            }
        }
    }

    private func familyRow(_ families: [DrinkFamily], current: DrinkFamily) -> some View {
        let liquid = DrinkGlassPalette.liquid(shown.liquid)
        return HStack(spacing: 0) {
            ForEach(Array(families.enumerated()), id: \.element) { offset, family in
                if offset > 0 { Spacer(minLength: 4) }
                Button {
                    jump(to: family)
                } label: {
                    Text(family.label)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        // The word stays Amber Ink: pale liquids (milk, white wine,
                        // water) would fall under 4.5:1 on white. The colour is the underline.
                        .foregroundStyle(family == current ? Theme.accentInk : Color.secondary)
                        .padding(.bottom, 5)
                        .overlay(alignment: .bottom) {
                            if family == current {
                                Capsule()
                                    .fill(liquid)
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

    // MARK: - Moves

    /// The scroll position of one family's drink pages. A nil written back
    /// mid-scroll keeps the last page rather than forgetting it.
    private func drinkPosition(_ family: DrinkFamily) -> Binding<String?> {
        Binding(
            get: { drinkPositions[family] ?? DrinkCatalog.first(in: family).id },
            set: { id in
                if let id { drinkPositions[family] = id }
            }
        )
    }

    /// Scrolls the disc to a drink without a finger: chevrons, the strip,
    /// VoiceOver and the sheet. `shown` is set first, so the position
    /// handlers see nothing new and play no second haptic.
    private func move(to drink: Drink) {
        guard drink != shown else { return }
        shown = drink
        syncPositions(to: drink, animated: true)
    }

    private func syncPositions(to drink: Drink, animated: Bool) {
        let update: () -> Void = {
            drinkPositions[drink.family] = drink.id
            familyPosition = drink.family.rawValue
        }
        if animated {
            withAnimation(reduceMotion ? Theme.quick : Self.moveSpring, update)
        } else {
            update()
        }
    }

    private func stepDrink(by delta: Int) {
        let drinks = DrinkCatalog.drinks(in: shown.family)
        guard let index = drinks.firstIndex(of: shown) else { return }
        let target = index + delta
        guard drinks.indices.contains(target) else { return }
        Haptics.light()
        move(to: drinks[target])
    }

    private func stepFamily(by delta: Int) {
        // Round and round: the arrows either side of the name never run out.
        let families = DrinkFamily.pickable
        guard let index = families.firstIndex(of: shown.family) else { return }
        let target = (index + delta + families.count) % families.count
        jump(to: families[target])
    }

    /// To another family, at the page it was left on (at first, the drink
    /// last picked there).
    private func jump(to family: DrinkFamily) {
        guard family != shown.family else { return }
        Haptics.light()
        let drink = drinkPositions[family].flatMap(DrinkCatalog.drink(id:)) ?? DrinkCatalog.first(in: family)
        move(to: drink)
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
        PourSound.play(drink)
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
        pourLiquid = drink.liquid
        beatDrinkID = drink.id
        pourBeat += 1
    }

    // MARK: - Memory

    /// Only a pick is remembered, never a scroll: the disc comes back to what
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

    private static func initialPositions() -> [DrinkFamily: String] {
        var positions: [DrinkFamily: String] = [:]
        for family in DrinkFamily.pickable { positions[family] = remembered(in: family).id }
        let start = restoredDrink()
        positions[start.family] = start.id
        return positions
    }

    /// Where the disc starts: the drink you picked last. A phone coming from
    /// the row (1.0.5 and before) has only the row's `lastDrink`, an id in the
    /// catalogue, so it starts on that. A first launch starts on beer, at the
    /// pils (Tim: "Begin bij bier"). Home seeds `shown` with this.
    static func restoredDrink() -> Drink {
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

// MARK: - Pour effects

/// One pour's worth of glass motion, played by `KeyframeAnimator`. At rest
/// everything is 1: no reveal running, head settled, no stretch.
private struct PourBeat {
    var scale: CGFloat = 1
    var headBoost: CGFloat = 1
    var reveal: Double = 1
    var settle: Double = 1
}

/// Seven drops of the drink rising from the foot of the glass to just under
/// its rim, from 300 ms into the pour to its end, fading as they go. The table is fixed, so every pour
/// looks the same: a pattern, not noise. One-shot per `trigger`.
private struct PourDrops: View {
    let liquid: Liquid
    let diameter: CGFloat
    let trigger: Int

    /// x offset from the centre (fraction of the disc), size in points, start
    /// delay and how far up it gets (fractions of the 600 ms and of the climb).
    private static let drops: [(x: CGFloat, size: CGFloat, delay: Double, reach: CGFloat)] = [
        (-0.10, 5, 0.00, 0.85),
        (0.06, 4, 0.08, 1.00),
        (-0.03, 6, 0.04, 0.70),
        (0.11, 5, 0.12, 0.90),
        (-0.13, 4, 0.16, 0.60),
        (0.02, 7, 0.02, 0.95),
        (0.09, 4, 0.20, 0.75),
    ]

    var body: some View {
        let colour = DrinkGlassPalette.liquid(liquid)
        // The glass stands 0.62 of the disc tall, centred: foot at 0.81,
        // rim at 0.19. The drops stop a little under the rim.
        let foot = diameter * 0.80
        let climb = diameter * (0.80 - 0.24)

        Color.clear
            .frame(width: diameter, height: diameter)
            .keyframeAnimator(initialValue: 0.0, trigger: trigger) { canvas, progress in
                canvas.overlay(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Self.drops.indices, id: \.self) { i in
                            let drop = Self.drops[i]
                            let local = min(max((progress - drop.delay) / (1 - drop.delay), 0), 1)
                            // Ease out: quick off the foot, slowing at the top.
                            let rise = 1 - (1 - local) * (1 - local)
                            Circle()
                                .fill(colour)
                                .frame(width: drop.size, height: drop.size)
                                // Fades in and out on a sine, so a resting disc
                                // (progress 0 or 1) shows nothing.
                                .opacity(sin(Double.pi * local))
                                .position(x: diameter * (0.5 + drop.x),
                                          y: foot - climb * drop.reach * CGFloat(rise))
                        }
                    }
                    .frame(width: diameter, height: diameter)
                }
            } keyframes: { _ in
                // Held for the first 300 ms of the pour, then up with it.
                KeyframeTrack {
                    LinearKeyframe(0.0, duration: 0.3)
                    LinearKeyframe(1.0, duration: 1.1)
                }
            }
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
