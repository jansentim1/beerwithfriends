import XCTest

/// Walks every screen against the Firebase emulators and saves a PNG per screen
/// into $SCREENSHOT_DIR (passed as TEST_RUNNER_SCREENSHOT_DIR to xcodebuild).
/// Appearance (light/dark) is set on the simulator by the workflow; the suffix
/// comes from $SCREENSHOT_SUFFIX.
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!
    private let env = ProcessInfo.processInfo.environment

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["-UseEmulators", "-UITestLogWithoutPhoto"]
        if name.contains("Populated") { app.launchArguments += ["-UITestAccount", "tim"] }
        if env["UNSHIELDED"] == "1" { app.launchArguments += ["-UITestUnshielded"] }
        app.launch()
    }

    /// Seeded account (tools/rig/seed.mjs): a mate with a photo drink and a
    /// place, groups with counts. Covers the screens the fresh-account
    /// walkthrough cannot: populated feed, map pins, groups, detail, username sheet.
    func testPopulated() throws {
        let testSignIn = app.buttons["signin.test"]
        XCTAssertTrue(testSignIn.waitForExistence(timeout: 10))
        testSignIn.tap()
        let log = app.descendants(matching: .any)["home.log"]
        let home = log.waitForExistence(timeout: 20)
        if !home { snap("08x-after-seeded-signin") }
        XCTAssertTrue(home, "home did not appear for the seeded account")
        sleep(2) // the feed and the map pins land
        snap("08-home-populated")
        // The rows with cheers and replies are the Feed tab since 2026-12-23;
        // its badge counts the sealed photos (the mates strip on Home went the
        // same day). The badge shows in 08-home-populated on the light run only:
        // the dark run finds the view-once photo already used up.
        // From Home the amber "n photos to view" pill on the map card opens the
        // Feed (light run; on the dark run the photo is used up and the pill is
        // gone, so the tab is the way in).
        let toView = app.buttons["home.toView"]
        if toView.waitForExistence(timeout: 5) {
            toView.tap()
        } else {
            let feedTab = app.buttons["tab.feed"]
            XCTAssertTrue(feedTab.waitForExistence(timeout: 10), "feed tab missing")
            feedTab.tap()
        }
        XCTAssertTrue(app.staticTexts["joost"].waitForExistence(timeout: 15), "mate's drinks missing")
        snap("08a-feed-rows")
        app.buttons["tab.beers"].tap()
        sleep(1)

        // The hero: one big glass, families left and right, drinks up and
        // down. Two swipes left on the disc land on spirits; the shots family
        // is one further. Snap each so the shapes are checked by eye.
        let hero = app.descendants(matching: .any)["home.log"]
        XCTAssertTrue(hero.waitForExistence(timeout: 5), "hero missing")
        hero.swipeLeft()
        sleep(1)
        snap("08j-hero-wine")
        hero.swipeLeft()
        hero.swipeLeft()
        hero.swipeLeft()
        sleep(1)
        snap("08k-hero-shots")
        // Every drink is also a list: the sheet is the VoiceOver path and the
        // way to find the last drink without swiping.
        let allDrinks = app.buttons["home.allDrinks"]
        XCTAssertTrue(allDrinks.waitForExistence(timeout: 5), "All drinks button missing")
        allDrinks.tap()
        XCTAssertTrue(app.buttons["home.drink.pils"].waitForExistence(timeout: 5), "All drinks sheet did not open")
        snap("08l-all-drinks")
        // Limoncello is the last row, thirty rows down a lazy List inside a
        // sheet: the first drag grows the sheet to its large detent, the rest
        // scroll the list. A slow press-and-drag on the list, not `swipeUp()`
        // on a row: the quick swipe landed as a tap on the row underneath and
        // poured a drink (rig 50529768026 ended in the camera).
        let bottle = app.buttons["home.drink.limoncello"]
        let sheetList = app.collectionViews.allElementsBoundByIndex.last ?? app.collectionViews.firstMatch
        // Existence is enough: a lazy List row exists only once it is laid out,
        // and asking `isHittable` of a row half off-screen throws.
        for _ in 0..<10 where !bottle.exists {
            let from = sheetList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85))
            let to = sheetList.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15))
            from.press(forDuration: 0.15, thenDragTo: to)
        }
        XCTAssertTrue(bottle.waitForExistence(timeout: 5), "limoncello missing from the All drinks sheet")
        snap("08m-all-drinks-end")
        let done = app.buttons["home.allDrinks.done"]
        if done.exists { done.tap() } else { app.swipeDown() }

        // The view-once photo (functions emulator serves getPhotoOnce). The seed
        // photo has a border, diagonals and a disc: any scaling is visible.
        // View-once means once: the light run uses it up, the dark run finds the
        // chip already "seen" and skips the viewer.
        app.buttons["tab.feed"].tap()
        let photo = app.buttons["home.photo"]
        if photo.waitForExistence(timeout: 10) {
            photo.tap()
            // The callable, the temp file and the cover animation take a few
            // seconds on the CI simulator: wait for the viewer's photo element.
            let viewerPhoto = app.descendants(matching: .any)["Photo from joost"]
            XCTAssertTrue(viewerPhoto.waitForExistence(timeout: 60), "photo viewer did not open")
            sleep(1)
            // The photo element must sit inside the screen: a scaled secure canvas
            // would report a frame wider than the screen (the "zoomed in" report).
            let image = app.images["photo.image"]
            XCTAssertTrue(image.waitForExistence(timeout: 5), "photo image element missing")
            XCTAssertTrue(app.staticTexts["photo.screenshotNotice"].exists,
                          "photo viewer does not say screenshots come out black")
            let screen = app.frame, frame = image.frame
            print("PHOTO-FRAME image=\(frame) screen=\(screen)")
            XCTAssertEqual(frame.width, screen.width, accuracy: 2, "photo not screen-wide: \(frame)")
            XCTAssertGreaterThanOrEqual(frame.height, screen.height * 0.9, "photo does not fill the screen: \(frame)")
            XCTAssertGreaterThanOrEqual(frame.minX, -2, "photo starts off-screen: \(frame)")
            snap(env["UNSHIELDED"] == "1" ? "08g-photo-viewer-unshielded" : "08g-photo-viewer")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(wait(until: { !viewerPhoto.exists }, timeout: 10), "photo viewer did not close")
        }

        // Who cheersed: joost's wine carries two cheers and a reply in the seed.
        let cheers = app.buttons["home.cheersList"].firstMatch
        if cheers.waitForExistence(timeout: 5) {
            cheers.tap()
            XCTAssertTrue(app.staticTexts["Menno"].waitForExistence(timeout: 10), "cheers names missing")
            snap("08h-cheers-sheet")
            app.buttons["reactions.done"].tap()
            sleep(1)
        }

        app.buttons["tab.map"].tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        sleep(3) // map tiles + pin framing
        snap("08b-map-pins")

        // The tab bar can swallow a tap while the map is still settling.
        app.buttons["tab.groups"].tap()
        if !app.staticTexts["De Kroeg"].waitForExistence(timeout: 8) {
            app.buttons["tab.groups"].tap()
        }
        XCTAssertTrue(app.staticTexts["De Kroeg"].waitForExistence(timeout: 10), "groups missing")
        // Groups are members-only: the seed puts only Joost in De Rivalen, so
        // tim's tab must not list it (rules deny the read, the app never asks).
        XCTAssertFalse(app.staticTexts["De Rivalen"].exists, "a group tim is not in is listed")
        snap("08c-groups-populated")
        app.staticTexts["De Kroeg"].firstMatch.tap()
        sleep(2)
        // The ranking of people inside the group: each row is one combined
        // accessibility element, so it is found by what that label carries
        // (the seed gives Tim 2 today and Joost 1).
        let joostRank = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "@joost"))
            .firstMatch
        XCTAssertTrue(joostRank.waitForExistence(timeout: 10), "per-member ranking missing")
        snap("08d-group-detail")

        // Notes sit under the ranking, so they need the scroll before they are
        // in the hierarchy at all (the List is lazy).
        app.swipeUp()
        let note = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "gejand"))
            .firstMatch
        XCTAssertTrue(note.waitForExistence(timeout: 10), "seeded group note missing")
        XCTAssertTrue(app.textFields["groups.detail.noteField"].exists, "note composer missing")
        snap("08i-group-notes")

        // One click to mate the whole group: seeded Sander is in De Kroeg and is
        // not one of tim's mates, so the button has someone to ask.
        app.swipeUp()
        XCTAssertTrue(app.buttons["groups.detail.addMates"].waitForExistence(timeout: 5),
                      "add-everyone-as-mates button missing")
        if app.buttons["Close"].exists { app.buttons["Close"].tap() } else { app.swipeDown() }

        app.buttons["tab.beers"].tap()
        // Home may be scrolled down from earlier steps: the header row with the
        // profile button is the first row of the list, so pull it back into view.
        if !app.buttons["home.profile"].waitForExistence(timeout: 3) {
            app.swipeDown(); app.swipeDown()
        }
        XCTAssertTrue(app.buttons["home.profile"].waitForExistence(timeout: 5), "profile button missing")
        app.buttons["home.profile"].tap()
        let nickname = app.buttons["settings.changeDisplayName"]
        XCTAssertTrue(nickname.waitForExistence(timeout: 5))
        nickname.tap()
        sleep(1)
        snap("08f-nickname-sheet")
        // A medium-detent sheet closes on a tap in the dimmed area above it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
        sleep(1)
        let username = app.buttons["settings.changeUsername"]
        XCTAssertTrue(username.waitForExistence(timeout: 5))
        username.tap()
        sleep(1)
        snap("08e-username-sheet")
    }

    /// The camera review screen with the caption strip. The simulator has no
    /// camera, so the app is launched straight into review on a drawn stand-in.
    func testCaptionStrip() throws {
        app.terminate()
        // The seeded account, so the relaunch lands on home rather than on the
        // username screen a fresh anonymous sign-in gets.
        app.launchArguments += ["-UITestAccount", "tim", "-UITestReviewSample"]
        app.launch()
        let testSignIn = app.buttons["signin.test"]
        XCTAssertTrue(testSignIn.waitForExistence(timeout: 10))
        testSignIn.tap()
        let log = app.descendants(matching: .any)["home.log"]
        // 40 s, not 20: the relaunch on a cold CI simulator took longer than 20 s
        // in rig 51272982771 (light run) while the dark run passed in 51 s total.
        XCTAssertTrue(log.waitForExistence(timeout: 40), "home did not appear")
        log.tap()
        let use = app.buttons["Use photo"]
        XCTAssertTrue(use.waitForExistence(timeout: 15), "review screen did not appear")
        let caption = app.textViews["camera.caption"]
        XCTAssertTrue(caption.waitForExistence(timeout: 5), "caption strip missing")
        XCTAssertEqual(caption.value as? String, "eindelijk vrijdag 🍻")
        XCTAssertTrue(caption.isHittable, "caption strip is behind the photo")
        snap("07b-review-caption")
    }

    override func tearDown() {
        // Whatever is on screen when a step fails is the most useful evidence;
        // one file per test, so the second test cannot overwrite the first's.
        let which = name.contains("Populated") ? "populated"
            : name.contains("Caption") ? "caption" : "walkthrough"
        snap("99-final-\(which)")
    }

    func testWalkthrough() throws {
        snap("01-signin")

        let testSignIn = app.buttons["signin.test"]
        XCTAssertTrue(testSignIn.waitForExistence(timeout: 10), "emulator sign-in button missing")
        testSignIn.tap()

        let field = app.textFields["onboarding.username"]
        let appeared = field.waitForExistence(timeout: 20)
        if !appeared { snap("01b-after-signin-tap") }
        XCTAssertTrue(appeared, "username screen did not appear")
        field.tap()
        field.typeText("tim\(Int.random(in: 1000...9999))")
        let claim = app.buttons["onboarding.claim"]
        XCTAssertTrue(wait(until: { claim.isEnabled }, timeout: 10), "username never became available")
        snap("02-username")
        claim.tap()

        // A fresh account's first screen is the invite (1.0.9): your link,
        // ready to send. Later lands on the empty feed.
        let invite = app.buttons["invite.share"]
        XCTAssertTrue(invite.waitForExistence(timeout: 20), "invite sheet did not appear after the claim")
        snap("02b-invite-mates")
        // The hero button really opens the system share sheet with the link.
        invite.tap()
        XCTAssertTrue(waitForShareSheet(), "share sheet did not open from the invite screen")
        snap("02c-invite-share-sheet")
        closeShareSheet()
        XCTAssertTrue(app.buttons["invite.group"].waitForExistence(timeout: 5), "invite sheet gone after the share sheet")
        // "Make a group for the crew" lands on Groups; a new group opens its
        // own detail with the code, the eyebrow saying it is just you, and
        // the invite as the filled pill.
        app.buttons["invite.group"].tap()
        let createGroup = app.buttons["groups.create"]
        XCTAssertTrue(createGroup.waitForExistence(timeout: 10), "Groups tab did not come up from the invite screen")
        snap("02d-groups-from-invite")
        createGroup.tap()
        let nameField = app.textFields["groups.name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5), "create-group sheet missing")
        nameField.tap()
        nameField.typeText("De Crew")
        app.buttons["groups.createConfirm"].tap()
        // The detail opens as soon as the stream carries the new row; the code
        // button is the sign it is up (the row behind it also says "just you",
        // so the text alone is not: light run of rig 51834640167).
        XCTAssertTrue(app.buttons["groups.detail.code"].waitForExistence(timeout: 15), "new group's detail did not open")
        let justYou = app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "JUST YOU SO FAR")).firstMatch
        XCTAssertTrue(justYou.waitForExistence(timeout: 5), "new group's detail does not say 'Just you so far'")
        snap("02e-new-group-detail")
        app.buttons["groups.detail.invite"].tap()
        XCTAssertTrue(waitForShareSheet(), "share sheet did not open from the group detail")
        closeShareSheet()
        XCTAssertTrue(app.buttons["groups.detail.done"].waitForExistence(timeout: 5))
        app.buttons["groups.detail.done"].tap()
        // The row of a group of one says what to do.
        let crewRow = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS[c] %@", "invite the crew")).firstMatch
        XCTAssertTrue(crewRow.waitForExistence(timeout: 10), "group row does not say 'invite the crew'")
        snap("02f-groups-one-member")
        app.buttons["tab.beers"].tap()

        let log = app.descendants(matching: .any)["home.log"]
        XCTAssertTrue(log.waitForExistence(timeout: 20), "home screen did not appear")
        snap("03-home-empty")

        // Tapping a glass pours it and opens the camera (a photo is mandatory).
        // With -UITestLogWithoutPhoto, Cancel logs the drink anyway (simulator has
        // no camera).
        log.tap()
        // The pour, frame by frame: screenshots as fast as the simulator takes
        // them for 4.5 s, named by the milliseconds since the tap, so the fill
        // can be read off the PNGs (Tim, 2026-12-24: "het glas gaat HEEL snel
        // vol als je er op klikt, waarom zie je dat niet?"). The pour is 2.6 s
        // and the camera comes at 3.0 s.
        burst("03p-pour", seconds: 4.0)
        snap("07-camera")
        let cancel = app.buttons["Cancel"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5), "camera did not open after the pour")
        cancel.tap()
        sleep(1)
        snap("04-home-beer")
        // Your own row (with the cheers it gathers) is on the Feed tab.
        app.buttons["tab.feed"].tap()
        XCTAssertTrue(app.staticTexts["You"].waitForExistence(timeout: 10), "logged beer row missing")
        snap("04a-feed-beer")
        // Your own row carries Share (1.0.9): the drink as a story-sized card.
        let share = app.buttons["home.share"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5), "share button missing on own row")
        share.tap()
        XCTAssertTrue(app.buttons["share.send"].waitForExistence(timeout: 15), "share card did not render")
        snap("04b-share-card")
        // Share really hands the image to the system sheet.
        app.buttons["share.send"].tap()
        XCTAssertTrue(waitForShareSheet(), "share sheet did not open from the share card")
        snap("04c-share-card-sheet")
        closeShareSheet()
        XCTAssertTrue(app.buttons["share.done"].waitForExistence(timeout: 5), "share card sheet gone after the share sheet")
        app.buttons["share.done"].tap()
        sleep(1)

        app.buttons["tab.mates"].tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        snap("05-friends")

        app.buttons["tab.map"].tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        // The empty map carries the "put me on the map" opt-in.
        XCTAssertTrue(app.buttons["map.sharePlace"].waitForExistence(timeout: 5),
                      "map empty state is missing the share-place button")
        snap("05b-map")

        app.buttons["tab.groups"].tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        snap("05c-groups")

        app.buttons["tab.beers"].tap()
        // Home may be scrolled down from earlier steps: the header row with the
        // profile button is the first row of the list, so pull it back into view.
        if !app.buttons["home.profile"].waitForExistence(timeout: 3) {
            app.swipeDown(); app.swipeDown()
        }
        XCTAssertTrue(app.buttons["home.profile"].waitForExistence(timeout: 5), "profile button missing")
        app.buttons["home.profile"].tap()
        XCTAssertTrue(app.navigationBars.element.waitForExistence(timeout: 5))
        snap("06-settings")
    }

    // MARK: - Helpers

    // `home.log` is the hero disc: a button that is also adjustable (VoiceOver
    // swipes through the drinks), so it is looked up by identifier across all
    // element types rather than under `app.buttons`.
    /// Screenshots back to back, without the settle sleep, each named with
    /// the milliseconds since the call: `03p-pour-0412`.
    private func burst(_ name: String, seconds: Double) {
        let start = Date()
        guard let dir = env["SCREENSHOT_DIR"] else { return }
        let suffix = env["SCREENSHOT_SUFFIX"] ?? ""
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        while Date().timeIntervalSince(start) < seconds {
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let shot = XCUIScreen.main.screenshot()
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)-\(String(format: "%04d", ms))\(suffix).png")
            try? shot.pngRepresentation.write(to: url)
        }
    }

    /// The system share sheet (UIActivityViewController) is a remote view, so
    /// it is found by its list container, or failing that by its Close button.
    private func waitForShareSheet(timeout: TimeInterval = 15) -> Bool {
        let list = app.otherElements["ActivityListView"]
        let close = app.buttons["Close"]
        return wait(until: { list.exists || close.exists }, timeout: timeout)
    }

    /// iOS 26's compact share sheet has no Close button, and `app.swipeDown()`
    /// from the screen's centre lands on the sheet underneath and drags that
    /// away instead (rig 51830842829 lost the invite screen that way). A tap
    /// in the dimmed strip at the very top dismisses only the share sheet.
    private func closeShareSheet() {
        let close = app.buttons["Close"]
        let list = app.otherElements["ActivityListView"]
        if close.waitForExistence(timeout: 2) {
            close.tap()
        } else {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
        }
        sleep(1)
        if list.exists {
            // Still up: a drag down on the sheet's own list, never on the screen.
            list.swipeDown()
            sleep(1)
        }
    }

    private func snap(_ name: String) {
        sleep(1) // let animations settle
        let shot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        guard let dir = env["SCREENSHOT_DIR"] else { return }
        let suffix = env["SCREENSHOT_SUFFIX"] ?? ""
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name)\(suffix).png")
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try? shot.pngRepresentation.write(to: url)
    }

    private func wait(until condition: @escaping () -> Bool, timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return condition()
    }
}
