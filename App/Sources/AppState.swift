import BeerKit
import Combine
import FirebaseAuth
import FirebaseFirestore
import Foundation
import UserNotifications

// COMPILE-PARKED (Task 9): no Xcode on this machine — written against
// Firebase iOS SDK 11 + BeerKit protocol signatures, not yet compiled.

/// App-wide session state. Task 10 views consume `phase` plus the service
/// protocols exposed here — they never touch Firebase types directly.
@MainActor
final class AppState: ObservableObject {
    enum Phase: Equatable {
        case loading
        case signedOut
        case needsUsername
        /// Signed in, but users/{uid} could not be fetched (offline, etc.).
        /// Onboarding shows a retry screen; never guess `.needsUsername` here
        /// (that could double-claim a username).
        case profileUnavailable
        case ready(UserProfile)
    }

    @Published private(set) var phase: Phase = .loading
    /// Username from a `pubdates://add/<username>` link, waiting for the Mates
    /// screen to consume it (survives cold launch and onboarding).
    @Published var pendingMateUsername: String?
    /// One-shot error copy for the active flow (sign-in / username claim / account).
    @Published var errorMessage: String?
    /// True once, right after a new account claims its username: the tab shell
    /// shows `InviteMatesSheet` over the empty feed (1.0.9). A username change
    /// or a plain sign-in never sets it.
    @Published var showInviteIntro = false
    /// True while the account is device-only (no Apple ID behind it). Settings
    /// shows the "add your Apple ID" row and warns before sign-out.
    @Published private(set) var isAnonymous = false

    let authService: any AuthServicing = FirebaseAuthService()
    /// Non-nil exactly while `phase == .ready`.
    private(set) var beerService: (any BeerServicing)?
    private(set) var friendService: (any FriendServicing)?
    private(set) var groupService: (any GroupServicing)?
    /// Group code from a `https://pubdates.web.app/join/<code>` link, waiting
    /// for the Groups screen to consume it.
    @Published var pendingGroupCode: String?

    private let pushRegistrar = PushRegistrar.shared
    private var authListener: AuthStateDidChangeListenerHandle?
    /// How long sign-out / deletion wait for the push-token cleanup. Firestore's
    /// async delete never returns offline, so this must not block the user.
    private let tokenCleanupTimeout: Double = 2

    /// Attach the Firebase auth listener. Call once from the root view's `.task`
    /// (after `FirebaseApp.configure()` has run in the AppDelegate).
    /// False once the server says this build is too old to run. Fails open: a
    /// failed read must never lock anyone out (see `VersionGate`).
    @Published public private(set) var needsUpdate = false

    /// Reads the update floor. Called once at launch, before and independently
    /// of sign-in, because an out-of-date build should not get as far as a feed.
    func checkVersionFloor() async {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String
        let snap = try? await Firestore.firestore().document("config/app").getDocument()
        let minimum = snap?.get("minBuild") as? Int
        needsUpdate = !VersionGate.isSupported(build: build, minimum: minimum)
    }

    func start() {
        guard authListener == nil else { return }
        authListener = Auth.auth().addStateDidChangeListener { [weak self] _, user in
            let uid = user?.uid
            Task { @MainActor [weak self] in
                await self?.handleAuthChange(uid: uid)
            }
        }
    }

    // MARK: - Flows driven by Task 10 views

    #if DEBUG
    /// UI tests only (emulator mode): anonymous auth stands in for Sign in with Apple.
    func signInForUITests() async {
        guard EmulatorConfig.isEnabled else { return }
        do {
            // `-UITestAccount tim` → the seeded tim@test.local (see tools/rig/seed.mjs);
            // otherwise a fresh anonymous user (onboarding screenshots).
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-UITestAccount"), i + 1 < args.count {
                _ = try await Auth.auth().signIn(withEmail: "\(args[i + 1])@test.local", password: "pubdates1")
            } else {
                _ = try await Auth.auth().signInAnonymously()
            }
        } catch {
            errorMessage = "Emulator sign-in failed: \(error.localizedDescription)"
        }
    }
    #endif

    func signInWithApple(idToken: String, nonce: String) async {
        do {
            _ = try await authService.signInWithApple(idToken: idToken, nonce: nonce)
            // The auth state listener advances `phase`.
        } catch {
            // Firebase side (token exchange). The code goes in the text so a
            // screenshot tells us whether it was network, audience or auth config.
            let nsError = error as NSError
            errorMessage = "Sign in failed. Try again. (\(nsError.domain) \(nsError.code))"
        }
    }

    /// "Continue without Apple ID": a device-only account. Added 2026-11-14 when
    /// Apple's sheet started refusing every first-time sign-up with "Sign Up Not
    /// Completed" on five different iPhones while nothing on our side changed.
    func signInWithoutApple() async {
        do {
            _ = try await authService.signInWithoutApple()
            // The auth state listener advances `phase`.
        } catch {
            let nsError = error as NSError
            errorMessage = "Couldn't create your account. Try again. (\(nsError.domain) \(nsError.code))"
        }
    }

    /// Settings → Add your Apple ID. Same account, now with an Apple ID behind
    /// it. Returns true on success; on failure `errorMessage` says why.
    func linkApple(idToken: String, nonce: String) async -> Bool {
        do {
            try await authService.linkApple(idToken: idToken, nonce: nonce)
            isAnonymous = authService.isAnonymous
            return true
        } catch AppleLinkError.usedByAnotherAccount {
            errorMessage = "That Apple ID already has its own PubDates account. Sign out and sign in with Apple to use that one instead."
        } catch {
            let nsError = error as NSError
            errorMessage = "Couldn't add your Apple ID. Try again. (\(nsError.domain) \(nsError.code))"
        }
        return false
    }

    /// Normalizes and claims `rawUsername`. On success flips straight to `.ready`.
    func claimUsername(_ rawUsername: String, displayName: String) async {
        guard let username = Username.normalize(rawUsername) else {
            errorMessage = "Usernames are 3 to 15 letters, numbers or _, and start with a letter."
            return
        }
        do {
            let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            let profile = try await authService.claimUsername(
                username, displayName: trimmedName.isEmpty ? username : trimmedName)
            becomeReady(profile)
            showInviteIntro = true
        } catch UsernameClaimError.taken {
            errorMessage = "@\(username) is already taken. Pick another."
        } catch {
            errorMessage = "Couldn't save your username. Try again."
        }
    }

    /// Settings → Change username. On success the whole session re-keys to the
    /// new profile (services are recreated, views get a fresh id).
    func changeUsername(_ rawUsername: String) async -> Bool {
        guard let username = Username.normalize(rawUsername) else {
            errorMessage = "Usernames are 3 to 15 letters, numbers or _, and start with a letter."
            return false
        }
        do {
            let profile = try await authService.changeUsername(to: username)
            becomeReady(profile)
            return true
        } catch UsernameClaimError.taken {
            errorMessage = "@\(username) is already taken. Pick another."
        } catch UsernameClaimError.tooSoon {
            errorMessage = "You can change your username once a day."
        } catch {
            errorMessage = "Couldn't change your username. Try again."
        }
        return false
    }

    /// Settings → Change nickname. Re-keys the session like a username change,
    /// so the feed's own rows and the next drink carry the new name.
    func changeDisplayName(_ rawDisplayName: String) async -> Bool {
        guard let displayName = DisplayName.normalize(rawDisplayName) else {
            errorMessage = "Nicknames are 1 to \(DisplayName.maxLength) characters."
            return false
        }
        do {
            let profile = try await authService.changeDisplayName(to: displayName)
            becomeReady(profile)
            return true
        } catch {
            errorMessage = "Couldn't change your nickname. Try again."
        }
        return false
    }

    /// Live availability check for the onboarding username picker (Task 10).
    /// `friendService` doesn't exist yet while `phase == .needsUsername`, so
    /// this reads the reservation doc directly (rules: any signed-in get).
    /// Returns nil when the lookup itself failed (offline etc.) — unknown.
    func isUsernameTaken(_ normalizedUsername: String) async -> Bool? {
        do {
            let snap = try await Firestore.firestore()
                .document("usernames/\(normalizedUsername)").getDocument()
            return snap.exists
        } catch {
            return nil
        }
    }

    /// Retry for `.profileUnavailable`.
    func retryLoadProfile() async {
        guard let uid = Auth.auth().currentUser?.uid else {
            phase = .signedOut
            return
        }
        phase = .loading
        await loadProfile(uid: uid)
    }

    func signOut() async {
        // While still authenticated: rules won't let us touch private/push after
        // sign-out, and a stale token would deliver this account's pushes to
        // whoever uses the device next. Bounded: offline it must still sign out.
        let registrar = pushRegistrar
        _ = await Timeout.run(seconds: tokenCleanupTimeout) { await registrar.clearToken() }
        do {
            try authService.signOut()
            // The auth state listener flips `phase` to `.signedOut`.
        } catch {
            errorMessage = "Couldn't sign out. Try again."
        }
    }

    func deleteAccount() async {
        let registrar = pushRegistrar
        _ = await Timeout.run(seconds: tokenCleanupTimeout) { await registrar.clearToken() }
        do {
            try await authService.deleteAccount()
            // Server erased data + auth user; the listener flips to `.signedOut`.
        } catch AccountDeletionError.retryDelete {
            // Data is gone, only the auth user survived. Retry once; if that also
            // fails, sign out locally rather than leave a zombie session on a uid
            // whose profile no longer exists.
            try? await Task.sleep(for: .seconds(1))
            do {
                try await authService.deleteAccount()
            } catch {
                try? authService.signOut()
                errorMessage = "Your data was deleted. Sign in again if you want a fresh start."
            }
        } catch {
            errorMessage = "Couldn't delete your account. Try again."
        }
    }

    // MARK: - Auth state

    private func handleAuthChange(uid: String?) async {
        isAnonymous = authService.isAnonymous
        guard let uid else {
            beerService = nil
            friendService = nil
            groupService = nil
            // Nothing may write as the previous user: queued actions stay queued
            // until someone signs in again.
            ReactionInbox.shared.setHandler(nil)
            pushRegistrar.setUser(uid: nil)
            phase = .signedOut
            return
        }
        await loadProfile(uid: uid)
    }

    private func loadProfile(uid: String) async {
        do {
            let snap = try await Firestore.firestore().document("users/\(uid)").getDocument()
            guard snap.exists, let username = snap.get("usernameLower") as? String else {
                phase = .needsUsername
                return
            }
            let profile = UserProfile(
                id: uid,
                username: username,
                displayName: snap.get("displayName") as? String ?? username,
                beerCount: snap.get("beerCount") as? Int ?? 0,
                createdAt: (snap.get("createdAt") as? Timestamp)?.dateValue() ?? Date()
            )
            becomeReady(profile)
        } catch {
            // Signed in but the profile fetch failed (offline, etc.). Don't force
            // `.needsUsername` — that could double-claim. Dedicated phase with retry.
            phase = .profileUnavailable
        }
    }

    /// The answer to a reaction on a drink that is no longer there: a local
    /// notification, because the tap came from the lock screen and the app may
    /// never come forward. Silent when notifications are off (then the tap
    /// could not have happened).
    private static func sayDrinkIsGone(ownerName: String) async {
        let content = UNMutableNotificationContent()
        content.title = "\(ownerName)'s drink is gone"
        content.body = "Too late for that one. You'll hear about the next."
        content.sound = nil
        let request = UNNotificationRequest(identifier: "drink-gone-\(UUID().uuidString)", content: content, trigger: nil)
        try? await UNUserNotificationCenter.current().add(request)
    }

    private func becomeReady(_ profile: UserProfile) {
        let service = FirebaseBeerService(uid: profile.id, ownerName: profile.displayName)
        beerService = service
        friendService = FirebaseFriendService(me: profile)
        groupService = FirebaseGroupService(uid: profile.id)
        // Quick replies tapped on a notification (possibly before this user was
        // even signed in) are written now, best effort: a failed one is not worth
        // an alert on a screen the user may never have opened. The notification
        // can outlive its drink (the server keeps one live drink per person), so
        // with the owner on the push the reaction goes to that person's current
        // drink, and when nothing of theirs is live a local notification says so
        // instead of silence (Tim, 2026-12-31).
        ReactionInbox.shared.setHandler { items in
            for item in items {
                var beerId = item.beerId
                if let ownerUid = item.ownerUid, let live = try? await service.liveBeers(ownerUid: ownerUid) {
                    switch ReactionTarget.resolve(requested: item.beerId, live: live) {
                    case .beer(let id): beerId = id
                    case .gone:
                        await Self.sayDrinkIsGone(ownerName: item.ownerName ?? "Your mate")
                        continue
                    }
                }
                switch item.action {
                case .cheers:
                    try? await service.cheers(beerId: beerId)
                case .reply(let kind):
                    try? await service.reply(beerId: beerId, reaction: kind.emoji)
                }
            }
        }
        phase = .ready(profile)
        // Ask for notification permission only once the user is fully onboarded,
        // then keep users/{uid}/private/push.token fresh. (Skipped in emulator
        // mode: the permission alert would block UI tests.)
        guard !EmulatorConfig.isEnabled else { return }
        pushRegistrar.startRegistration()
        pushRegistrar.setUser(uid: profile.id)
    }
}
