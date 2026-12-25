import BeerKit
import SwiftUI

// COMPILE-PARKED (Task 10): no Xcode on this machine — written against
// iOS 17 SDK APIs under Swift 6 concurrency, not yet compiled.

/// The main screen: the drink hero (one big glass; a tap pours it and goes
/// straight to the camera) and the live feed.
/// Consumes ONLY BeerKit (`HomeViewModel`, protocols) — never Firebase types;
/// the screenshot reporter closure is injected pre-wired by RootView.
///
/// Layout follows docs/design/direction.md: large title "PubDates" collapsing on
/// scroll, then the hero: one drawn glass on an amber disc, swiped through the
/// families and their drinks, one tap to pour (all inside the scroll view, so
/// the title collapses natively), then the last hour of drinks as plain rows.
/// Every row carries the glass that was picked, draining over its first 15 minutes.
/// Home is two tabs over one feed (Tim, 2026-12-23: "ik wil liever wel die
/// lijstview, misschien nieuwe tab?"): `.hero` is the Beers tab (the glass, the
/// mates strip, the map), `.feed` is the Feed tab (the rows with photos, cheers
/// and replies). Both are this view, sharing one `HomeViewModel`.
enum HomeMode { case hero, feed }

struct HomeView: View {
    let mode: HomeMode
    @ObservedObject private var viewModel: HomeViewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let profile: UserProfile
    private let friendService: any FriendServicing
    /// nil until known; drives which empty state shows and, under three, the
    /// invite card at the top of the feed (1.0.9). Refreshed with the feed.
    @State private var mateCount: Int?
    /// The drink whose share card is open (my own rows only).
    @State private var shareBeer: BeerLog?
    private let screenshotReporter: @Sendable (String) async -> Void

    /// True while the camera owns the screen. It is opened by a glass tap, never
    /// on its own: a drink without a photo is not a drink (Tim: "ik wil eigenlijk
    /// dat je altijd een foto moet toevoegen").
    @State private var showCamera = false
    /// Raised when the location was refused (or Location Services are off):
    /// instead of a dead end, you type where you are (Tim, 2026-10-15).
    @State private var showTypedPlace = false
    /// The place typed in that sheet, for the drink waiting for its photo. Set
    /// by Post, consumed with the photo; nil means the drink asks the device.
    @State private var typedPlace: String?
    @State private var photoViewer: PhotoViewerItem?
    /// The drink whose cheers list is open. Re-read from the live feed while the
    /// sheet is up, so a cheers landing now shows up in it.
    @State private var reactionsBeerId: String?
    /// The drink whose names the reaction picker asked for, held until the picker
    /// has actually gone: two sibling `.sheet`s presenting back to back is the
    /// SwiftUI pattern where the second one silently never appears.
    @State private var pendingReactionsBeerId: String?
    /// The drink a reaction is being picked for.
    @State private var reactionTarget: BeerLog?
    /// Shared with the other Home tab through the shell: a pull on either
    /// restarts the one feed stream.
    @Binding private var feedEpoch: Int
    @State private var reportTarget: BeerLog?
    @State private var showReportDialog = false
    @State private var blockTarget: BeerLog?
    @State private var showBlockDialog = false
    @State private var infoMessage: String?
    /// The drink picked this session, on the disc or in the All drinks sheet.
    /// A change moves the disc to it; pouring is `heroPickCount`'s job.
    @State private var selectedDrink: Drink?
    /// The drink on the disc, picked or just paged to. Here rather than in
    /// the hero so the All drinks sheet can tick it; seeded with your last
    /// pick, the same memory the hero's scroll positions start from.
    @State private var shownDrink = DrinkHeroView.restoredDrink()
    /// Bumped after a pick in the sheet: the hero pours `selectedDrink`.
    @State private var heroPickCount = 0
    /// The glass that has been poured and is waiting for its photo. Set on the
    /// tap, consumed by `onCapture` — so a drink still sitting here when the
    /// camera closes is a cancelled shot, and nothing gets logged.
    @State private var pendingDrink: Drink?
    /// Bumped when the flow a tap started is over (photo taken, or cancelled):
    /// the hero drops its local pour and the feed owns the glass again.
    @State private var pourReset = 0
    /// The All drinks sheet: every family as a section, the list fallback for
    /// the hero's swipes.
    @State private var showAllDrinks = false
    @State private var showSettings = false
    /// The drink picked in that sheet, held until the sheet is really gone
    /// (see `allDrinksDismissed`).
    @State private var allDrinksPick: Drink?
    /// Anchor for the feed's minute tick. Stable across re-renders, unlike a
    /// fresh `.now` in the body, so the schedule never restarts.
    @State private var glassClock = Date()
    /// Drives the seen clock from outside the render pass (see `tickSeenClock`).
    private let seenClock = Timer.publish(every: 30, on: .main, in: .common).autoconnect()
    /// True for 1.5 s after a locked tap: the footnote goes amber so the reason
    /// the tap did nothing is where the eye already is.
    @State private var lockedNudge = false
    /// Latest nudge wins — an older one must not switch the caption back early.
    @State private var lockedNudgeToken = 0

    static let reportReasons = ["Not a drink", "Inappropriate photo", "Harassment", "Other"]

    init(
        mode: HomeMode,
        profile: UserProfile,
        viewModel: HomeViewModel,
        friendService: any FriendServicing,
        feedEpoch: Binding<Int>,
        screenshotReporter: @escaping @Sendable (String) async -> Void
    ) {
        self.mode = mode
        self.profile = profile
        self.friendService = friendService
        self.screenshotReporter = screenshotReporter
        _viewModel = ObservedObject(wrappedValue: viewModel)
        _feedEpoch = feedEpoch
    }

    var body: some View {
        NavigationStack {
            // The reader only measures the viewport: the hero's disc is sized
            // from its width.
            GeometryReader { proxy in
                // The glasses on the rows drain over an hour: one tick a
                // minute re-renders their levels (and retires an expired photo
                // chip) without a timer of our own. While the one-minute lock
                // runs, the same tick goes to 1 s so "next in Ns" counts down —
                // and drops back to 60 s the moment it is over.
                TimelineView(.periodic(from: glassClock, by: isLocked ? 1 : 60)) { context in
                    // The view model already filtered against the seen clock
                    // on this tick; the hard expiry is re-checked here so a
                    // row cannot outlive it between ticks.
                    let rows = viewModel.feed.filter { $0.expiresAt > context.date }
                    if mode == .hero {
                        heroScreen(rows: rows, now: context.date, size: proxy.size, bottomInset: proxy.safeAreaInsets.bottom)
                    } else {
                    ScrollViewReader { scroller in
                    List {
                        if mode == .feed {
                        Section {
                            feedHeader(rows: rows, now: context.date)
                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                        // Fewer than three mates and rows to read: the invite
                        // sits above them (the empty states carry it themselves).
                        if !rows.isEmpty, let count = mateCount, count < 3 {
                            Section {
                                inviteCard(mateCount: count)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }
                        }
                        }

                        // The empty states ("Quiet round", "Nobody to hear you yet")
                        // live on the Feed tab only since 2026-12-23 (Tim: "mag dat
                        // al weg? je hebt feed los van de kaart"): the Beers tab is
                        // the glass, the strip and the map, nothing else.
                        if rows.isEmpty && mode == .feed {
                            Section {
                                emptyState
                                    .listRowInsets(EdgeInsets(top: 24, leading: 24, bottom: 24, trailing: 24))
                                    .listRowSeparator(.hidden)
                                    .listRowBackground(Color.clear)
                            }
                        } else if mode == .feed {
                            // No eyebrow above the feed: the relative time on every row
                            // already says these are the last hour.
                            Section {
                                ForEach(rows) { beer in
                                    feedRow(beer, now: context.date)
                                }
                                // Rows sit straight on the ground; the plain list's
                                // own row background is the system black in dark mode.
                                .listRowBackground(Color.clear)
                            }
                        }
                    }
                    // A disc on the Beers tab asked for this row: the shell has
                    // switched tabs by now; the beat lets the list lay out first.
                    .onReceive(NotificationCenter.default.publisher(for: .pubDatesSwitchToFeed)) { note in
                        guard mode == .feed, let id = note.object as? String else { return }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                            withAnimation(reduceMotion ? Theme.quick : Theme.spring) {
                                scroller.scrollTo(id, anchor: .top)
                            }
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .background(Theme.ground.ignoresSafeArea())
                    .listSectionSeparator(.hidden)
                    // Room for the floating tab bar.
                    .contentMargins(.bottom, 100, for: .scrollContent)
                    // Pull-to-refresh works on the empty state too: the hero row keeps
                    // the list scrollable even with no beers.
                    .refreshable {
                        feedEpoch += 1
                    }
                    // Signature interaction: a new row springs in at the top. Reduce
                    // Motion downgrades it to a crossfade.
                    .animation(reduceMotion ? Theme.quick : Theme.spring, value: viewModel.feed.map(\.id))
                    }  // ScrollViewReader
                    }  // mode
                }
            }
            // The hero's top corners carry the buttons instead.
            .toolbar(.hidden, for: .navigationBar)
            .alert("Oops", isPresented: errorBinding) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
        }
        // Changing the id cancels the previous start(); the new one awaits the old
        // stream's teardown itself, so no sleep is needed here.
        .task(id: feedEpoch) {
            // One stream for both tabs: the Beers tab (always alive, it is the
            // first tab) runs it; the Feed tab only reads the shared model.
            if mode == .hero { await viewModel.start() }
        }
        // Rows on screen start their two hours; rows whose two hours are up go.
        .onReceive(seenClock) { _ in tickSeenClock() }
        .onChange(of: viewModel.feed.count) { _, _ in viewModel.markVisibleAsSeen() }
        // Which silence to show. Refreshed with the feed (pull, foreground), so
        // adding a mate on the Mates tab flips the empty state when you come back.
        .task(id: feedEpoch) {
            if let mates = try? await friendService.friends() { mateCount = mates.count }
        }
        .onChange(of: scenePhase) { oldPhase, newPhase in
            // Coming back to the foreground restarts the stream (re-snapshots the
            // friend list). iOS goes background → inactive → active, so compare
            // against anything-but-active rather than `.background`.
            if mode == .hero, newPhase == .active, oldPhase != .active {
                feedEpoch += 1
            }
        }
        // The second half of a glass tap: the shot is what logs the drink. The
        // camera dismisses itself on both "Use photo" and Cancel, so `onDismiss`
        // is where a cancelled round is undone.
        .fullScreenCover(isPresented: $showCamera, onDismiss: cameraDismissed) {
            CameraView { data, caption in
                // Consuming `pendingDrink` here is also how `cameraDismissed()`
                // tells a used camera from a cancelled one.
                let drink = pendingDrink ?? DrinkCatalog.default
                let place = typedPlace
                pendingDrink = nil
                typedPlace = nil
                pourReset += 1 // the logged row takes the glass from here
                Task {
                    await viewModel.logBeer(photoJPEG: data, drink: drink, caption: caption,
                                            typedPlace: place, myUid: profile.id)
                }
            }
            .ignoresSafeArea()
        }
        // Location refused: type the place, then the same camera as always. The
        // camera opens from `onDismiss`, once this sheet is really gone — two
        // presentations handing over mid-flight is the one that never appears.
        .sheet(isPresented: $showTypedPlace, onDismiss: typedPlaceDismissed) {
            TypedPlaceSheet { place in typedPlace = place }
        }
        // A pick here is a tap on the disc: same lock, same pour, same camera,
        // run from `onDismiss` so the camera never presents over a sheet that
        // is still leaving, and the pour plays where you can see it.
        .sheet(isPresented: $showSettings) {
            SettingsView(profile: profile)
        }
        .sheet(isPresented: $showAllDrinks, onDismiss: allDrinksDismissed) {
            AllDrinksSheet(current: shownDrink) { drink in
                allDrinksPick = drink
                showAllDrinks = false
            }
        }
        .sheet(item: $reactionTarget, onDismiss: openPendingReactions) { beer in
            ReactionPickerSheet(
                ownerName: beer.ownerUid == profile.id ? "You" : beer.ownerName,
                hasCheersed: viewModel.cheersedBeerIds.contains(beer.id),
                alreadyReacted: beer.replies[profile.id] != nil,
                onSend: { raw in
                    if raw == Reaction.cheers {
                        Task { await viewModel.cheers(beer) }
                    } else {
                        Task { await viewModel.reply(beer, reaction: raw, myUid: profile.id) }
                    }
                },
                // Only the intent is recorded here; the handover waits for this
                // sheet to be gone (see `openPendingReactions`).
                onSeeWho: { pendingReactionsBeerId = beer.id }
            )
        }
        .sheet(isPresented: reactionsBinding) {
            if let beer = viewModel.feed.first(where: { $0.id == reactionsBeerId }) {
                ReactionsSheet(beer: beer, ownerLabel: beer.ownerUid == profile.id ? "You" : beer.ownerName)
            }
        }
        .sheet(item: $shareBeer) { beer in
            ShareCardSheet(beer: beer, profile: profile)
                .presentationDetents([.large])
        }
        .fullScreenCover(item: $photoViewer) { item in
            PhotoViewerView(
                load: item.load,
                ownerName: item.ownerName,
                caption: item.caption,
                beerId: item.id,
                // Explicit @Sendable wrapper: passing the stored property through
                // the SwiftUI content closure drops the attribute (compiler warning).
                screenshotReporter: { [screenshotReporter] id in await screenshotReporter(id) },
                onDismiss: { photoViewer = nil }
            )
        }
        .confirmationDialog(
            "Report this drink",
            isPresented: $showReportDialog,
            titleVisibility: .visible,
            presenting: reportTarget
        ) { beer in
            ForEach(Self.reportReasons, id: \.self) { reason in
                Button(reason) { submitReport(beer: beer, reason: reason) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Block \(blockTarget?.ownerName ?? "this user")?",
            isPresented: $showBlockDialog,
            titleVisibility: .visible,
            presenting: blockTarget
        ) { beer in
            Button("Block \(beer.ownerName)", role: .destructive) {
                submitBlock(uid: beer.ownerUid, name: beer.ownerName)
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("Blocking ends your friendship and hides your beers from each other. They won't be notified.")
        }
        // On its own node (the outer stack) — a second .alert on the same view
        // as the error alert would collide; separate nodes both work.
        .alert("PubDates", isPresented: infoBinding) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(infoMessage ?? "")
        }
    }

    // MARK: - Header

    /// The top corners: a plus for every drink on the left, search (the Mates
    /// tab) and your profile (Settings, as a sheet) on the right. The PUBDATES
    /// sticker between them went on 2026-12-23 to give the screen back to the
    /// glass and the mates (Tim: "haal logo weg zodat er meer ruimte komt").
    private var homeHeader: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.light()
                showAllDrinks = true
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(ChromeButtonStyle(size: 56))
            .accessibilityLabel("All drinks")
            .accessibilityHint("Every drink, family by family")
            .accessibilityIdentifier("home.allDrinks")
            Spacer(minLength: 2)
            // Search and profile share one pill, as in the mockup.
            HStack(spacing: 0) {
                Button {
                    Haptics.light()
                    NotificationCenter.default.post(name: .pubDatesSwitchToFriends, object: nil)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.label)
                        .frame(width: 50, height: 56)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Find mates")
                .accessibilityIdentifier("home.search")
                Button {
                    Haptics.light()
                    showSettings = true
                } label: {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.label)
                        .frame(width: 50, height: 56)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Your profile and settings")
                .accessibilityIdentifier("home.profile")
            }
            .padding(.horizontal, 4)
            .background(Theme.chrome, in: Capsule())
        }
    }

    // MARK: - Hero

    /// The glass owns the screen: swipe to what you are drinking (Tim: "je moet
    /// selecteren wat voor drankje"; families across, drinks up and down, see
    /// `DrinkHeroView`) and the tap pours that glass, then hands the
    /// screen to the camera — every drink carries a photo (Tim: "pour the glass en
    /// dan gaat hij gelijk naar camera modus"), so the tap itself logs nothing.
    /// The glass you picked STAYS full and drains with the drink, and for the
    /// minute after a log the disc is locked: a tap shakes instead of pouring
    /// ("the pour animation should not then clear, but it should also prevent
    /// someone from spamming the button"). One footnote sits under the hero,
    /// and everything is disabled while a photo uploads.
    private func heroRow(now: Date, width: CGFloat) -> some View {
        // Your own newest drink: which glass stays full, and how full it still is.
        let mine = viewModel.latestOwnDrink(myUid: profile.id)
        return VStack(alignment: .leading, spacing: 8) {
            DrinkHeroView(
                selected: $selectedDrink,
                shown: $shownDrink,
                isBusy: viewModel.isUploadingPhoto,
                currentDrink: mine?.served,
                // Draining on the timeline tick, so the glass on the disc
                // and the glass on your feed row are the same drink.
                currentLevel: mine?.fillLevel(now: now) ?? 0,
                isLocked: isLocked,
                pourReset: pourReset,
                pickCount: heroPickCount,
                // 78 % of the row (the screen less its 16 pt insets), at most
                // 320: the rows left for the Feed tab, so the coaster and the
                // glasses get the room (Tim, 2026-12-23: "meer ruimte voor de
                // cirkel en de glazen"). 268 pt on a 375 pt phone.
                discDiameter: min(max(0, width - 32) * 0.78, 320),
                onPick: { drink in
                    // Remembered, not logged: the camera takes it from here.
                    pendingDrink = drink
                    openCameraAfterPour(drink)
                },
                onLockedTap: { flashLockedCaption() },
                onShowAll: { showAllDrinks = true }
            )

            // One footnote does both jobs: the invitation, and — while the lock
            // runs — the reason and the wait, counting down on the same tick.
            Text(caption)
                .font(.caption.weight(.semibold))
                .foregroundStyle(lockedNudge ? Theme.accentInk : Theme.label)
                .animation(Theme.quick, value: lockedNudge)
                .padding(.horizontal, 14)
                .frame(minHeight: 32)
                .background(Theme.pill, in: Capsule())
                .frame(maxWidth: .infinity)
                // 18 pt under the drink name (was 6; Tim, 2026-12-23: "tap to
                // pour knopje iets lager", it sat tight against the title).
                .padding(.top, 18)
        }
        .disabled(viewModel.isUploadingPhoto)
    }

    // MARK: - Pour, then camera

    /// The pour gets the screen to itself before the camera takes it: the glass
    /// fills over `Theme.pour` (350 ms, or the 180 ms `Theme.quick` under Reduce
    /// Motion) and the cover comes up on the beat after it, so the gesture reads
    /// as one move — pour, then shoot — rather than a sheet cutting it off.
    private func openCameraAfterPour(_ drink: Drink) {
        typedPlace = nil
        Task { @MainActor in
            // A drink carries where it was had, so the permission is settled
            // here — before the camera, while the pour is still running (Tim,
            // 2026-10-03: "i want people to need to accept location to post").
            // Asking after the shot would throw away a photo just taken.
            // The CI simulator has no one to tap the system prompt, so emulator
            // mode skips the gate exactly as push registration does. Release
            // builds never take this branch.
            // `||` short-circuits through an autoclosure, which cannot carry an
            // await — spell the branch out instead.
            let allowed: Bool
            if EmulatorConfig.isEnabled {
                allowed = true
            } else {
                allowed = await LocationPlaceProvider.shared.requestPermission()
            }
            // The pour plays before anything takes the screen: the camera, or
            // the typed-place sheet when location is refused (that sheet used
            // to come up at once and cut the pour short). Until 2026-12-23 the
            // camera came after 0.35 s over a 1.4 s pour ("nu gaat 't wel heel
            // snel"); then as the glass reached the brim, which still covered
            // the sound's last 0.2 s plus its fade (Tim, 2026-12-24: "de camera
            // is open voordat het geluid klaar is"); then pour + 0.4 s so the
            // sound finished first. Same day, with the glass down to 2.2 s:
            // "het schenkgeluid mag doorgaan als camera al open is", so the
            // cover starts 0.2 s after the glass is full and the 2.8 s sound
            // runs on under it (the capture session has no audio input, so
            // it does not interrupt playback). Reduce Motion no longer
            // shortens this: the pour and its sound run full length there as
            // well (see DrinkHeroView.drinkPage).
            try? await Task.sleep(for: .seconds(DrinkHeroView.pourDuration(for: drink) + 0.2))
            // A second pick during the pour wins; only the drink still
            // pending gets a camera.
            guard pendingDrink == drink, !showCamera else { return }
            guard allowed else {
                // No location (refused, restricted, or Location Services off):
                // the drink stays poured and you type where you are instead.
                // App Review 5.1.1(iv): offer a manual place when Location is declined.
                showTypedPlace = true
                return
            }
            showCamera = true
        }
    }

    /// The All drinks sheet closed. A drink picked in it goes through exactly
    /// what a tap on the disc does; Done left none and nothing happens.
    /// Setting `selectedDrink` is what shows and pours it on the disc.
    private func allDrinksDismissed() {
        guard let drink = allDrinksPick else { return }
        allDrinksPick = nil
        // Locked or not, the disc moves to what you chose: a locked pick still
        // shows where you will be when the minute is up, without pouring.
        selectedDrink = drink
        if isLocked {
            flashLockedCaption()
            return
        }
        Haptics.success()
        pendingDrink = drink
        heroPickCount += 1
        openCameraAfterPour(drink)
    }

    /// The typed-place sheet closed. Post left a place behind: on to the camera,
    /// exactly as a granted location would. Cancel (or "Use my location
    /// instead") left none: the glass goes back and nothing is logged.
    private func typedPlaceDismissed() {
        guard pendingDrink != nil, typedPlace != nil else {
            pendingDrink = nil
            typedPlace = nil
            pourReset += 1
            return
        }
        showCamera = true
    }

    /// The camera closed. `onCapture` consumes `pendingDrink`, so one still
    /// sitting here means the shot was cancelled: the glass goes back to its
    /// resting level and nothing is logged — except under the UI-test flag below.
    private func cameraDismissed() {
        guard let drink = pendingDrink else { return }
        let place = typedPlace
        pendingDrink = nil
        typedPlace = nil
        pourReset += 1
        if Self.logsCancelledDrinkWithoutPhoto {
            Task { await viewModel.logBeer(photoJPEG: nil, drink: drink, typedPlace: place, myUid: profile.id) }
        }
    }

    /// The CI simulator has no camera, so the screenshot test can never take a
    /// photo: launched with `-UITestLogWithoutPhoto`, a cancelled camera logs the
    /// pending drink without one. DEBUG-only and opt-in — always false in a
    /// shipped build, where a cancelled shot logs nothing.
    private static var logsCancelledDrinkWithoutPhoto: Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains("-UITestLogWithoutPhoto")
        #else
        false
        #endif
    }

    // MARK: - The one-minute lock

    /// True while `HomeViewModel` would refuse the next drink (60 s).
    private var isLocked: Bool {
        viewModel.cooldownRemaining(myUid: profile.id) > 0
    }

    /// The footnote under the hero: the invitation, or the wait.
    private var caption: String {
        let remaining = viewModel.cooldownRemaining(myUid: profile.id)
        guard remaining > 0 else { return "Tap to pour · swipe for more" }
        // Ceil, so the last second still reads "next in 1s" rather than "0s".
        return "Enjoy that one first · next in \(Int(remaining.rounded(.up)))s"
    }

    /// A locked tap flashes the footnote amber for a beat, then lets it go quiet
    /// again — the countdown itself stays put.
    private func flashLockedCaption() {
        lockedNudgeToken += 1
        let token = lockedNudgeToken
        lockedNudge = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if lockedNudgeToken == token { lockedNudge = false }
        }
    }

    /// The seen clock. Deliberately NOT driven from inside the `TimelineView`
    /// body: touching the view model while a body is being evaluated re-enters
    /// the render loop, which hangs the accessibility snapshot (and the UI
    /// tests with it). A timer outside the body is an event, not a render.
    private func tickSeenClock() {
        viewModel.refreshVisibility()
        viewModel.markVisibleAsSeen()
    }

    // MARK: - Reactions

    private func openReactions(_ beer: BeerLog) {
        Haptics.light()
        reactionsBeerId = beer.id
    }

    /// Runs when the reaction picker has finished dismissing, so the names sheet
    /// is the only presentation in flight when it goes up.
    private func openPendingReactions() {
        guard let id = pendingReactionsBeerId else { return }
        pendingReactionsBeerId = nil
        reactionsBeerId = id
    }

    /// A drink that expires while its sheet is open closes it rather than
    /// freezing a row that no longer exists.
    private var reactionsBinding: Binding<Bool> {
        Binding(
            get: { reactionsBeerId != nil && viewModel.feed.contains { $0.id == reactionsBeerId } },
            set: { if !$0 { reactionsBeerId = nil } }
        )
    }

    // MARK: - Empty state

    /// Two different silences (Gijs, 2026-09-16, a screenshot of "Nobody to hear
    /// you yet" with a full mates list): no mates yet, or mates who are simply
    /// not drinking right now. Only the first one asks you to add someone.
    @ViewBuilder
    private var emptyState: some View {
        if let count = mateCount, count > 0 {
            VStack(spacing: 10) {
                Text("Quiet round")
                    .font(Theme.displayTitle2)
                Text("Nobody's drinking right now. Tap the glass and your mates hear it.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                // One or two mates is a quiet round most nights: the invite
                // stays until there are three (1.0.9).
                if count < 3 {
                    inviteLink(emphasis: .tinted)
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity)
        } else {
            noMatesState
        }
    }

    /// Your mate link in the share sheet, as a pill. The same link the Mates
    /// tab and the QR sheet hand out, so a mate lands in the same place.
    private func inviteLink(emphasis: PillButtonStyle.Emphasis) -> some View {
        ShareLink(item: URL(string: MateLink.link(for: profile.username))!,
                  subject: Text("Add me on PubDates"),
                  message: Text("Add me on PubDates. Tap the link and it opens the app and adds me, or gets you the app first.")) {
            // Spelled out: in the feed card the row's width made the system
            // drop to the icon alone (rig 51821552663).
            Label("Invite mates", systemImage: "square.and.arrow.up")
                .labelStyle(.titleAndIcon)
        }
        .buttonStyle(PillButtonStyle(emphasis: emphasis))
        .frame(minHeight: 44)
        .accessibilityLabel("Invite mates")
        .accessibilityHint("Opens the share sheet with your link")
        .accessibilityIdentifier("home.invite")
    }

    /// The card above the rows while there are fewer than three mates: who
    /// hears you now, and the link that changes it. A card like a row, so it
    /// reads as part of the feed rather than a banner.
    private func inviteCard(mateCount: Int) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(mateCount == 0 ? "Nobody hears you yet" : mateCount == 1 ? "One mate hears you" : "Two mates hear you")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(Theme.label)
                Text("A round needs a crew. Send your link.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            inviteLink(emphasis: .filled)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("feed.inviteCard")
    }

    private var noMatesState: some View {
        VStack(spacing: 10) {
            Text("Nobody to hear you yet")
                .font(Theme.displayTitle2)
            Text("Add a mate and they get a push the moment you tap.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            // The link first: sending it is the one move that fills this
            // screen (1.0.9). Typing a username stays for the mate already here.
            HStack(spacing: 10) {
                inviteLink(emphasis: .filled)
                Button {
                    Haptics.light()
                    NotificationCenter.default.post(name: .pubDatesSwitchToFriends, object: nil)
                } label: {
                    Text("Add a mate")
                }
                .buttonStyle(PillButtonStyle(emphasis: .tinted))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("Add a mate")
                .accessibilityHint("Opens the Friends tab")
                .accessibilityIdentifier("home.addMate")
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Feed

    private func feedRow(_ beer: BeerLog, now: Date) -> some View {
        let isMine = beer.ownerUid == profile.id
        let isAccessibilitySize = dynamicTypeSize.isAccessibilitySize

        // The pills never wrap (fixedSize). When the row is crowded (a chip, two
        // reply pills and cheers) ViewThatFits drops them under the name instead
        // of squeezing them into letter-by-letter capsules (seen on device).
        let identity = VStack(alignment: .leading, spacing: 2) {
            // "You" stays a standalone static text — the UI test looks for it.
            Text(isMine ? "You" : beer.ownerName)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(Theme.label)
                .lineLimit(isAccessibilitySize ? nil : 1)
            metadataLine(for: beer, isAccessibilitySize: isAccessibilitySize, now: now)
        }
        let pills = HStack(spacing: 8) {
            photoChip(for: beer, now: now)
            replyPills(for: beer)
            reactionControl(for: beer, isMine: isMine)
        }
        .fixedSize(horizontal: true, vertical: false)

        return HStack(alignment: .top, spacing: 12) {
            drinkGlass(for: beer, name: isMine ? profile.displayName : beer.ownerName, now: now)

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 12) {
                    identity.frame(maxWidth: .infinity, alignment: .leading)
                    pills
                }
                VStack(alignment: .leading, spacing: 8) {
                    identity
                    pills
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        // A card, as in the mockup: the row sits on its own slab of surface.
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface))
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
        .listRowSeparator(.hidden)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if !isMine {
                Button(role: .destructive) {
                    blockTarget = beer
                    showBlockDialog = true
                } label: {
                    Label("Block", systemImage: "hand.raised")
                }
                Button {
                    reportTarget = beer
                    showReportDialog = true
                } label: {
                    Label("Report", systemImage: "exclamationmark.bubble")
                }
                .tint(Theme.accent)
            }
        }
        .contextMenu {
            if isMine {
                Button {
                    shareBeer = beer
                } label: {
                    Label("Share card", systemImage: "square.and.arrow.up")
                }
            } else {
                // Quick replies first: the everyday actions, above the reporting
                // ones (long-press is the only place they live on a row — the row
                // itself stays a two-control affair).
                reactButton(for: beer)
                Button {
                    openReactions(beer)
                } label: {
                    Label("Who cheersed", systemImage: "person.2")
                }
                Button {
                    reportTarget = beer
                    showReportDialog = true
                } label: {
                    Label("Report", systemImage: "exclamationmark.bubble")
                }
                Button(role: .destructive) {
                    blockTarget = beer
                    showBlockDialog = true
                } label: {
                    Label("Block \(beer.ownerName)", systemImage: "hand.raised")
                }
            }
        }
    }

    /// Relative time, with the opt-in place after it when the beer carries one:
    /// "2 min · 📍 Café De Zon". One secondary line; the place is the part that
    /// truncates, since the time is what every row promises.
    /// "just now", "9 min", "2 h", "1 d": whole units, no seconds ticking.
    static func relativeLabel(_ date: Date, now: Date) -> String {
        let s = max(0, now.timeIntervalSince(date))
        if s < 60 { return "just now" }
        if s < 3600 { return "\(Int(s / 60)) min" }
        if s < 86400 { return "\(Int(s / 3600)) h" }
        return "\(Int(s / 86400)) d"
    }

    @ViewBuilder
    private func metadataLine(for beer: BeerLog, isAccessibilitySize: Bool, now: Date) -> some View {
        let time = Text(Self.relativeLabel(beer.createdAt, now: now))
        let place: String? = beer.place.flatMap { $0.isEmpty ? nil : $0 }
        Group {
            if let place {
                (time + Text(" · 📍 \(place)"))
                    .truncationMode(.tail)
                    // Concatenated Text is a single accessibility element, so the
                    // label has to carry both halves — the pin glyph would
                    // otherwise be read out as "pin".
                    .accessibilityLabel(
                        "\(beer.createdAt.formatted(.relative(presentation: .named))), at \(place)"
                    )
            } else {
                time
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(isAccessibilitySize ? nil : 1)
    }

    /// The glass that stands in for an avatar: what they are drinking, draining
    /// from full at the tap to empty 15 minutes later.
    // MARK: - Beers tab

    /// The Beers tab as one screen (Tim, 2026-12-23: "de map mag nu groter tot
    /// onderaan"): the hero with the buttons in its top corners and the map
    /// taking every point that is left, down to the bottom edge under the
    /// floating tab bar. No mates strip since 23-12 ("moet dat er nog in?"):
    /// the Feed tab's badge carries the count of photos to view. Sized from the viewport, so it is the
    /// same picture on a 375 pt phone and a 430 pt one: the coaster from the
    /// width, the map from what remains. Taller than the screen only on the
    /// smallest phones at large type, and then it scrolls. Pull to refresh.
    private func heroScreen(rows: [BeerLog], now: Date, size: CGSize, bottomInset: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                // 48 pt above the coaster keeps its arc clear of the search/profile
                // pill at 78 % width (at 28 pt they touched: "nu is het te krap").
                heroRow(now: now, width: size.width)
                    .padding(.top, 48)
                    .overlay(alignment: .top) { homeHeader }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
                HomeMapCard(beers: rows, myUid: profile.id, now: now,
                            sealedIds: Set(rows.filter { $0.ownerUid != profile.id && isSealed($0, now: now) }.map(\.id)))
                    .frame(minHeight: 150, maxHeight: .infinity)
            }
            .frame(minHeight: size.height + bottomInset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .ignoresSafeArea(edges: .bottom)
        .background(Theme.ground.ignoresSafeArea())
        .refreshable { feedEpoch += 1 }
    }

    // MARK: - Feed header

    /// The Feed tab's title band: who is out and how many photos wait for you.
    private func feedHeader(rows: [BeerLog], now: Date) -> some View {
        let mates = rows.filter { $0.ownerUid != profile.id }
        let toView = mates.filter { isSealed($0, now: now) }.count
        let line: String
        if mates.isEmpty {
            line = "Who is drinking right now, with the cheers and replies."
        } else if toView > 0 {
            line = "\(mates.count) out · \(toView) photo\(toView == 1 ? "" : "s") to view"
        } else {
            line = "\(mates.count) out right now"
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text("Feed")
                .font(Theme.displayLarge)
                .foregroundStyle(Theme.label)
            Text(line)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.labelSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("feed.title")
    }

    /// A mate's photo you can still open once.
    private func isSealed(_ beer: BeerLog, now: Date) -> Bool {
        beer.photoChipState(viewedByMe: viewModel.viewedBeerIds.contains(beer.id), now: now) == .sealed
    }

    private func drinkGlass(for beer: BeerLog, name: String, now: Date) -> some View {
        let level = beer.fillLevel(now: now)
        return DrinkGlassArt(drink: beer.served, level: level, size: 44)
            .frame(width: 56, height: 56)
            // Cream under the pen lines, as on the coaster.
            .background(Theme.cream, in: Circle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(name) is having \(beer.served.label), glass \(Int(level * 100)) percent"
            )
    }

    @ViewBuilder
    private func photoChip(for beer: BeerLog, now: Date) -> some View {
        switch beer.photoChipState(viewedByMe: viewModel.viewedBeerIds.contains(beer.id), now: now) {
        case .sealed:
            Button {
                openPhoto(beer)
            } label: {
                Text("📸 View once")
            }
            .buttonStyle(PillButtonStyle(emphasis: .filled))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel("View photo once")
            .accessibilityHint("You can only look at this photo one time")
            .accessibilityIdentifier("home.photo")
        case .seen:
            StatusPill(text: "Seen")
                .accessibilityLabel("Photo already seen")
        case .none, .expired:
            EmptyView()
        }
    }

    /// One reaction per mate per drink, from the row's long-press menu. Already
    /// reacted (this launch or an earlier one — the server mirrors reactions onto
    /// the drink) disables the item rather than hiding it.
    private func reactButton(for beer: BeerLog) -> some View {
        Button {
            reactionTarget = beer
        } label: {
            Label("React", systemImage: "face.smiling")
        }
        .disabled(beer.replies[profile.id] != nil)
        .accessibilityIdentifier("home.react")
    }

    /// What came back, on every row including your own: the owner is exactly who
    /// wants to see it. Distinct reactions, most-used first, at most three so a
    /// popular drink cannot crowd the row; the sheet has the rest.
    @ViewBuilder
    private func replyPills(for beer: BeerLog) -> some View {
        ForEach(beer.reactionTallies.prefix(3), id: \.reaction) { tally in
            Button {
                openReactions(beer)
            } label: {
                StatusPill(text: tally.count > 1
                           ? "\(Reaction.short(tally.reaction)) \(tally.count)"
                           : Reaction.short(tally.reaction))
            }
            .buttonStyle(.plain)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel(Self.reactionLabel(tally.reaction, count: tally.count))
            .accessibilityHint("See who reacted")
        }
    }

    /// VoiceOver reads the tally in words, since the reaction itself may be an
    /// emoji it would otherwise spell out ("2 reacted fire").
    private static func reactionLabel(_ reaction: String, count: Int) -> String {
        count == 1 ? "1 reacted \(reaction)" : "\(count) reacted \(reaction)"
    }

    /// Your own row carries no cheers button — you can't cheers yourself, and a
    /// permanently disabled control is noise. It shows the tally only once there
    /// is one to show.
    @ViewBuilder
    private func reactionControl(for beer: BeerLog, isMine: Bool) -> some View {
        if isMine {
            // Your drink as a story-sized card with the link on it (1.0.9):
            // the one place the app asks you to show it outside the app.
            Button {
                Haptics.light()
                shareBeer = beer
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
            }
            .buttonStyle(PillButtonStyle(emphasis: .tinted))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityLabel("Share this \(beer.served.label.lowercased()) as a card")
            .accessibilityIdentifier("home.share")
            if beer.cheersCount > 0 {
                // The tally is the way in to the names.
                Button {
                    openReactions(beer)
                } label: {
                    StatusPill(text: "🍻 \(beer.cheersCount)")
                }
                .buttonStyle(.plain)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                .accessibilityLabel("\(beer.cheersCount) cheers")
                .accessibilityHint("See who cheersed")
                .accessibilityIdentifier("home.cheersList")
            }
        } else {
            cheersButton(for: beer)
        }
    }

    private func cheersButton(for beer: BeerLog) -> some View {
        // One tap opens everything you can send back, cheers included: sending a
        // cheers straight from the pill made the other reactions invisible. Once
        // cheersed the pill goes quiet, and the sheet's 🍻 tile does too.
        let hasCheersed = viewModel.cheersedBeerIds.contains(beer.id)
        return Button {
            Haptics.light()
            reactionTarget = beer
        } label: {
            HStack(spacing: 4) {
                Text("🍻")
                Text("\(beer.cheersCount)")
                    .monospacedDigit()
            }
        }
        .buttonStyle(PillButtonStyle(emphasis: hasCheersed ? .quiet : .tinted))
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .accessibilityLabel(
            hasCheersed
                ? "Cheersed, \(beer.cheersCount) so far"
                : "Cheers, \(beer.cheersCount) so far"
        )
        .accessibilityHint("Opens cheers and the other reactions")
    }

    // MARK: - Actions

    /// The viewer comes up on the tap itself; it runs the fetch and shows the
    /// spinner meanwhile (the callable is 0.1–0.35 s warm, seconds cold, and
    /// before this the pill just sat there for that long).
    private func openPhoto(_ beer: BeerLog) {
        let viewModel = viewModel
        photoViewer = PhotoViewerItem(
            id: beer.id,
            ownerName: beer.ownerUid == profile.id ? "You" : beer.ownerName,
            caption: beer.caption,
            load: {
                if let url = await viewModel.openPhoto(beer) { return .file(url) }
                // openPhoto put the reason in errorMessage for the Home alert;
                // the viewer shows it in place instead, so take it back out.
                let message = viewModel.errorMessage ?? "Couldn't open the photo."
                viewModel.errorMessage = nil
                return .failed(message)
            }
        )
    }

    private func submitReport(beer: BeerLog, reason: String) {
        Task {
            do {
                try await friendService.report(beerId: beer.id, uid: beer.ownerUid, reason: reason)
                infoMessage = "Thanks, we'll take a look."
            } catch {
                viewModel.errorMessage = "Couldn't send your report. Try again."
            }
        }
    }

    private func submitBlock(uid: String, name: String) {
        Task {
            do {
                // Only writes the block doc; the server severs the friendship.
                try await friendService.block(uid: uid)
                infoMessage = "\(name) is blocked."
                feedEpoch += 1 // restart the stream so their beers drop out
            } catch {
                viewModel.errorMessage = "Couldn't block. Try again."
            }
        }
    }

    // MARK: - Bindings

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { viewModel.errorMessage != nil },
            set: { if !$0 { viewModel.errorMessage = nil } }
        )
    }

    private var infoBinding: Binding<Bool> {
        Binding(
            get: { infoMessage != nil },
            set: { if !$0 { infoMessage = nil } }
        )
    }
}

/// Identifiable payload for the photo-viewer fullScreenCover.
private struct PhotoViewerItem: Identifiable {
    let id: String // beerId
    let ownerName: String
    let caption: String?
    let load: @MainActor @Sendable () async -> PhotoLoad
}

extension Notification.Name {
    /// Posted by the Home empty state's "Add a mate" button; the app shell
    /// observes it and selects the Friends tab (wiring lands with the shell).
    static let pubDatesSwitchToFriends = Notification.Name("pubDatesSwitchToFriends")
    /// Posted by a disc in the mates strip with the drink id as `object`: the
    /// shell brings the Feed tab forward and the Feed scrolls to that row.
    static let pubDatesSwitchToFeed = Notification.Name("pubDatesSwitchToFeed")
}
