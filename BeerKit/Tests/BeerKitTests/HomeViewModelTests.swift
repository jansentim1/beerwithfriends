import Foundation
import Testing
@testable import BeerKit

final class FakeBeerService: BeerServicing, @unchecked Sendable {
    var logged: [(BeerLog, Data?)] = []
    var logError: Error?
    /// Set to hold `logBeer` until released (simulates a slow server ack).
    var logGate: CheckedContinuation<Void, Never>?
    var holdLog = false
    var cheersed: [String] = []
    var cheersError: Error?
    var photoResult: Result<URL, Error> = .success(URL(string: "https://x.test/p.jpg")!)
    var viewed: Set<String> = ["seen1"]
    var viewedDelayNs: UInt64 = 0
    var cheersedOnServer: Set<String> = []
    var cheersLookups: [[String]] = []
    var observeCount = 0
    var terminations = 0
    var feedContinuation: AsyncThrowingStream<[BeerLog], Error>.Continuation?
    var nextId = 0

    func newBeerLog(hasPhoto: Bool, drink: Drink) -> BeerLog {
        nextId += 1
        let now = Date(timeIntervalSince1970: 500 + Double(nextId))
        return BeerLog(id: "new\(nextId)", ownerUid: "me", ownerName: "Me", createdAt: now,
                       expiresAt: BeerLog.expiry(from: now), hasPhoto: hasPhoto, drink: drink.legacyKind,
                       variant: drink.id)
    }
    func logBeer(_ beer: BeerLog, photoJPEG: Data?) async throws {
        logged.append((beer, photoJPEG))
        if holdLog {
            await withCheckedContinuation { logGate = $0 }
        }
        if let logError { throw logError }
    }
    func observeFeed() -> AsyncThrowingStream<[BeerLog], Error> {
        observeCount += 1
        return AsyncThrowingStream { continuation in
            self.feedContinuation = continuation
            continuation.onTermination = { _ in self.terminations += 1 }
        }
    }
    func cheers(beerId: String) async throws {
        if let cheersError { throw cheersError }
        cheersed.append(beerId)
    }
    var replies: [(String, String)] = []
    var replyError: Error?
    func reply(beerId: String, reaction: String) async throws {
        if let replyError { throw replyError }
        replies.append((beerId, reaction))
    }
    func fetchPhotoOnce(beerId: String) async throws -> URL { try photoResult.get() }
    func viewedBeerIds() async throws -> Set<String> {
        if viewedDelayNs > 0 { try? await Task.sleep(nanoseconds: viewedDelayNs) }
        return viewed
    }
    func cheersedBeerIds(among beerIds: [String]) async throws -> Set<String> {
        cheersLookups.append(beerIds)
        return cheersedOnServer.intersection(beerIds)
    }
}

func makeBeer(_ id: String, createdAt: TimeInterval, hasPhoto: Bool = false, owner: String = "u2") -> BeerLog {
    let t = Date(timeIntervalSince1970: createdAt)
    return BeerLog(id: id, ownerUid: owner, ownerName: "Joost", createdAt: t,
                   expiresAt: BeerLog.expiry(from: t), hasPhoto: hasPhoto)
}

@MainActor
func startAndWaitForSubscription(_ vm: HomeViewModel, _ svc: FakeBeerService) async -> Task<Void, Never> {
    let before = svc.observeCount
    let running = Task { await vm.start() }
    while svc.observeCount == before || svc.feedContinuation == nil { await Task.yield() }
    return running
}

@MainActor
func waitForFeed(_ vm: HomeViewModel) async {
    for _ in 0..<200 where vm.feed.isEmpty { await Task.yield() }
}

@Suite struct HomeViewModelTests {
    let now = { Date(timeIntervalSince1970: 500) }

    // MARK: Logging

    @Test @MainActor func logBeerShowsRowBeforeServerAck() async {
        let svc = FakeBeerService()
        svc.holdLog = true
        let vm = HomeViewModel(service: svc, now: now)
        let logging = Task { await vm.logBeer(photoJPEG: nil) }
        while svc.logGate == nil { await Task.yield() }
        #expect(vm.feed.first?.id == "new1")           // visible while the write is in flight
        #expect(vm.isUploadingPhoto == false)          // plain beers never block the button
        svc.logGate?.resume()
        await logging.value
        #expect(vm.feed.map(\.id) == ["new1"])
    }

    @Test @MainActor func logBeerFailureRemovesRowAndReports() async {
        let svc = FakeBeerService()
        svc.logError = PhotoFetchError.notFound
        let vm = HomeViewModel(service: svc, now: now)
        await vm.logBeer(photoJPEG: nil)
        #expect(vm.feed.isEmpty)
        #expect(vm.errorMessage != nil)
    }

    @Test @MainActor func snapshotWithSameIdDoesNotDuplicate() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now)
        let running = await startAndWaitForSubscription(vm, svc)
        await vm.logBeer(photoJPEG: nil)
        let fromServer = vm.feed[0]
        svc.feedContinuation?.yield([fromServer, makeBeer("b1", createdAt: 400)])
        await Task.yield(); await Task.yield()
        #expect(vm.feed.map(\.id) == ["new1", "b1"])
        running.cancel(); await running.value
    }

    @Test @MainActor func pendingRowSurvivesStaleSnapshot() async {
        let svc = FakeBeerService()
        svc.holdLog = true
        let vm = HomeViewModel(service: svc, now: now)
        let running = await startAndWaitForSubscription(vm, svc)
        let logging = Task { await vm.logBeer(photoJPEG: nil) }
        while svc.logGate == nil { await Task.yield() }
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)]) // predates the local write
        await Task.yield(); await Task.yield()
        #expect(vm.feed.map(\.id) == ["new1", "b1"])
        svc.logGate?.resume()
        await logging.value
        running.cancel(); await running.value
    }

    @Test @MainActor func photoUploadBlocksSecondPhotoOnly() async {
        let svc = FakeBeerService()
        svc.holdLog = true
        let vm = HomeViewModel(service: svc, now: now)
        let first = Task { await vm.logBeer(photoJPEG: Data([1])) }
        while svc.logGate == nil { await Task.yield() }
        #expect(vm.isUploadingPhoto)
        await vm.logBeer(photoJPEG: Data([2]))         // ignored while uploading
        #expect(svc.logged.count == 1)
        svc.logGate?.resume()
        await first.value
        #expect(vm.isUploadingPhoto == false)
    }

    // MARK: Feed lifecycle

    @Test @MainActor func startSubscribesBeforeViewedIdsResolve() async {
        let svc = FakeBeerService()
        svc.viewedDelayNs = 200_000_000
        let vm = HomeViewModel(service: svc, now: now)
        let running = await startAndWaitForSubscription(vm, svc)
        #expect(vm.viewedBeerIds.isEmpty)              // feed is live, view state still loading
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)])
        await Task.yield(); await Task.yield()
        #expect(vm.feed.map(\.id) == ["b1"])
        try? await Task.sleep(nanoseconds: 300_000_000)
        #expect(vm.viewedBeerIds == ["seen1"])
        running.cancel(); await running.value
    }

    @Test @MainActor func startFiltersExpiredAndSorts() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 200_000) })
        let running = await startAndWaitForSubscription(vm, svc)
        let expired = makeBeer("expired", createdAt: 100_000, owner: "u3")   // expires a day later, still < now
        let older = makeBeer("older", createdAt: 197_000, owner: "u4")
        let newer = makeBeer("newer", createdAt: 199_000)
        // Same owner as `newer`, so it is superseded: one row per person.
        let replaced = makeBeer("replaced", createdAt: 198_000)
        svc.feedContinuation?.yield([expired, older, newer, replaced])
        await Task.yield(); await Task.yield()
        #expect(vm.feed.map(\.id) == ["newer", "older"])
        running.cancel(); await running.value
    }

    @Test @MainActor func restartTearsDownPreviousStreamFirst() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now)
        let first = await startAndWaitForSubscription(vm, svc)
        first.cancel()
        let second = await startAndWaitForSubscription(vm, svc)
        #expect(svc.observeCount == 2)
        #expect(svc.terminations >= 1)                 // old listener removed, not leaked
        second.cancel(); await second.value
        #expect(svc.terminations == 2)
    }

    @Test @MainActor func streamErrorResubscribesSilently() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now, retryDelay: { _ in .milliseconds(1) })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.finish(throwing: PhotoFetchError.notFound)
        while svc.observeCount < 2 { await Task.yield() }
        #expect(vm.errorMessage == nil)                // one hiccup is not an alert
        #expect(svc.observeCount == 2)
        running.cancel(); await running.value
    }

    @Test @MainActor func repeatedStreamErrorsSurfaceAfterThree() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now, retryDelay: { _ in .milliseconds(1) })
        let running = await startAndWaitForSubscription(vm, svc)
        for n in 2...4 {
            svc.feedContinuation?.finish(throwing: PhotoFetchError.notFound)
            while svc.observeCount < n { await Task.yield() }
        }
        #expect(vm.errorMessage != nil)
        running.cancel(); await running.value
    }

    // MARK: Cheers

    @Test @MainActor func cheersStateLoadsForFeedBeers() async {
        let svc = FakeBeerService()
        svc.cheersedOnServer = ["b1"]
        let vm = HomeViewModel(service: svc, now: now)
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400), makeBeer("b2", createdAt: 300, owner: "u3")])
        for _ in 0..<10 { await Task.yield() }
        #expect(vm.cheersedBeerIds == ["b1"])
        #expect(svc.cheersLookups == [["b1", "b2"]])
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400), makeBeer("b2", createdAt: 300, owner: "u3")])
        for _ in 0..<5 { await Task.yield() }
        #expect(svc.cheersLookups.count == 1)          // no re-lookup for known ids
        running.cancel(); await running.value
    }

    @Test @MainActor func cheersIsOptimisticAndIdempotent() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now)
        let beer = makeBeer("b1", createdAt: 400)
        await vm.cheers(beer)
        await vm.cheers(beer)  // duplicate tap ignored
        #expect(svc.cheersed == ["b1"])
        #expect(vm.cheersedBeerIds == ["b1"])
    }

    @Test @MainActor func cheersFailureRollsBack() async {
        let svc = FakeBeerService()
        svc.cheersError = PhotoFetchError.notFound
        let vm = HomeViewModel(service: svc, now: now)
        await vm.cheers(makeBeer("b1", createdAt: 400))
        #expect(vm.cheersedBeerIds.isEmpty)
        #expect(vm.errorMessage != nil)
    }

    @Test @MainActor func cheersAlreadyOnServerKeepsMark() async {
        let svc = FakeBeerService()
        svc.cheersError = CheersError.alreadyCheersed
        let vm = HomeViewModel(service: svc, now: now)
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)])
        await waitForFeed(vm)
        await vm.cheers(vm.feed[0])
        #expect(vm.cheersedBeerIds == ["b1"])
        #expect(vm.feed[0].cheersCount == 0)           // optimistic +1 undone
        #expect(vm.errorMessage == nil)
        running.cancel(); await running.value
    }

    // MARK: Photo

    @Test @MainActor func openPhotoMarksViewed() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: now)
        let url = await vm.openPhoto(makeBeer("b1", createdAt: 400, hasPhoto: true))
        #expect(url != nil)
        #expect(vm.viewedBeerIds.contains("b1"))
    }

    @Test @MainActor func openPhotoAlreadyViewedSetsError() async {
        let svc = FakeBeerService()
        svc.photoResult = .failure(PhotoFetchError.alreadyViewed)
        let vm = HomeViewModel(service: svc, now: now)
        let url = await vm.openPhoto(makeBeer("b1", createdAt: 400, hasPhoto: true))
        #expect(url == nil)
        #expect(vm.errorMessage != nil)
    }
}

final class FakePlaces: PlaceProviding, @unchecked Sendable {
    var place: String?
    var coordinate: Coordinate?
    var delayNs: UInt64 = 0
    func currentPlace() async -> PlaceResult? {
        if delayNs > 0 { try? await Task.sleep(nanoseconds: delayNs) }
        return place.map { PlaceResult(name: $0, coordinate: coordinate) }
    }
}

@Suite struct ReplyTests {
    @Test @MainActor func replyIsOptimisticAndSwitches() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 500) })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)])
        await waitForFeed(vm)
        await vm.reply(vm.feed[0], reaction: "🔥", myUid: "me")
        await vm.reply(vm.feed[0], reaction: "🔥", myUid: "me")     // same again: nothing sent
        await vm.reply(vm.feed[0], reaction: "lekker", myUid: "me") // a switch (since 25-12-2026)
        #expect(vm.feed[0].replies["me"] == "lekker")
        #expect(svc.replies.map(\.1) == ["🔥", "lekker"])
        #expect(vm.feed[0].reactionTallies.map(\.reaction) == ["lekker"])
        running.cancel(); await running.value
    }
    @Test @MainActor func failedSwitchKeepsThePreviousReaction() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 500) })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)])
        await waitForFeed(vm)
        await vm.reply(vm.feed[0], reaction: "🔥", myUid: "me")
        svc.replyError = PhotoFetchError.notFound
        await vm.reply(vm.feed[0], reaction: "😂", myUid: "me")
        #expect(vm.feed[0].replies["me"] == "🔥")
        #expect(vm.errorMessage != nil)
        running.cancel(); await running.value
    }
    @Test @MainActor func replyFailureRollsBack() async {
        let svc = FakeBeerService()
        svc.replyError = PhotoFetchError.notFound
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 500) })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("b1", createdAt: 400)])
        await waitForFeed(vm)
        await vm.reply(vm.feed[0], reaction: "😩", myUid: "me")
        #expect(vm.feed[0].replies.isEmpty)
        #expect(vm.errorMessage != nil)
        running.cancel(); await running.value
    }
}

@Suite struct CooldownTests {
    @Test @MainActor func secondLogWithinAMinuteIsRefused() async {
        let svc = FakeBeerService()
        var clock = Date(timeIntervalSince1970: 500)
        let vm = HomeViewModel(service: svc, now: { clock })
        #expect(await vm.logBeer(photoJPEG: nil, drink: DrinkCatalog.legacy(.pils), myUid: "me"))
        #expect(vm.cooldownRemaining(myUid: "me") > 0)
        #expect(await vm.logBeer(photoJPEG: nil, drink: DrinkCatalog.legacy(.wine), myUid: "me") == false)
        #expect(svc.logged.count == 1)
        clock = clock.addingTimeInterval(61)
        #expect(vm.cooldownRemaining(myUid: "me") == 0)
        #expect(await vm.logBeer(photoJPEG: nil, drink: DrinkCatalog.legacy(.wine), myUid: "me"))
        #expect(svc.logged.count == 2)
    }
    @Test @MainActor func latestOwnDrinkIgnoresMates() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 500) })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("mate", createdAt: 499)])   // ownerUid u2
        await waitForFeed(vm)
        #expect(vm.latestOwnDrink(myUid: "me") == nil)
        #expect(vm.cooldownRemaining(myUid: "me") == 0)
        running.cancel(); await running.value
    }
}

@Suite struct DrinkTests {
    @Test @MainActor func logCarriesTheChosenDrink() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, now: { Date(timeIntervalSince1970: 500) })
        let witbier = DrinkCatalog.drink(id: "witbier")!
        await vm.logBeer(photoJPEG: nil, drink: witbier)
        // Both fields go out: the exact drink, and the old-style glass for
        // apps from before families (a witbier stands in as a pils).
        #expect(svc.logged.first?.0.variant == "witbier")
        #expect(svc.logged.first?.0.drink == .pils)
        #expect(vm.feed.first?.served == witbier)
    }
    @Test func glassEmptiesInFifteenMinutes() {
        let t0 = Date(timeIntervalSince1970: 0)
        let beer = BeerLog(id: "b", ownerUid: "u", ownerName: "n", createdAt: t0, expiresAt: BeerLog.expiry(from: t0), hasPhoto: false)
        #expect(beer.fillLevel(now: t0) == 1)
        #expect(abs(beer.fillLevel(now: t0.addingTimeInterval(30 * 60)) - 0.5) < 0.001)
        #expect(beer.fillLevel(now: t0.addingTimeInterval(60 * 60)) == 0)
        #expect(abs(beer.fillLevel(now: t0.addingTimeInterval(15 * 60)) - 0.75) < 0.001)
        #expect(beer.fillLevel(now: t0.addingTimeInterval(3 * 3600)) == 0)   // still in the feed, empty
    }
    @Test func coordinateRoundsToAHundredMetres() {
        let c = Coordinate(latitude: 52.3702157, longitude: 4.8951679)
        #expect(c.latitude == 52.37 && c.longitude == 4.895)
    }
    @Test @MainActor func placeCoordinateIsStoredWithThePlace() async {
        let svc = FakeBeerService()
        let places = FakePlaces(); places.place = "Café De Zon"; places.coordinate = Coordinate(latitude: 52.37, longitude: 4.895)
        let vm = HomeViewModel(service: svc, placeProvider: places, now: { Date(timeIntervalSince1970: 500) })
        await vm.logBeer(photoJPEG: nil)
        #expect(svc.logged.first?.0.placeCoordinate == Coordinate(latitude: 52.37, longitude: 4.895))
    }
}

@Suite struct PlaceTests {
    @Test @MainActor func rowShowsBeforePlaceResolvesThenCarriesIt() async {
        let svc = FakeBeerService()
        let places = FakePlaces(); places.place = "Café De Zon"; places.delayNs = 100_000_000
        let vm = HomeViewModel(service: svc, placeProvider: places, now: { Date(timeIntervalSince1970: 500) })
        let logging = Task { await vm.logBeer(photoJPEG: nil) }
        try? await Task.sleep(nanoseconds: 20_000_000)
        #expect(vm.feed.first?.id == "new1")          // visible before the lookup finishes
        #expect(vm.feed.first?.place == nil)
        await logging.value
        #expect(vm.feed.first?.place == "Café De Zon")
        #expect(svc.logged.first?.0.place == "Café De Zon")   // persisted with the place
    }
    @Test @MainActor func noProviderOrNilPlaceLogsWithoutPlace() async {
        let svc = FakeBeerService()
        let vm = HomeViewModel(service: svc, placeProvider: FakePlaces(), now: { Date(timeIntervalSince1970: 500) })
        await vm.logBeer(photoJPEG: nil)
        #expect(svc.logged.first?.0.place == nil)
    }
    @Test @MainActor func placeIsTruncatedToLimit() async {
        let svc = FakeBeerService()
        let places = FakePlaces(); places.place = String(repeating: "x", count: 100)
        let vm = HomeViewModel(service: svc, placeProvider: places, now: { Date(timeIntervalSince1970: 500) })
        await vm.logBeer(photoJPEG: nil)
        #expect(svc.logged.first?.0.place?.count == BeerLog.placeMaxLength)
    }
}

@Suite struct TimeoutTests {
    @Test func returnsValueWhenFast() async {
        let v = await Timeout.run(seconds: 1) { 42 }
        #expect(v == 42)
    }
    @Test func returnsNilWhenSlow() async {
        let v: Int? = await Timeout.run(seconds: 0.05) {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            return 1
        }
        #expect(v == nil)
    }
}

@Suite struct SeenClockTests {
    /// A row on screen starts its two hours; two hours later it leaves, without
    /// any new snapshot arriving.
    @Test @MainActor func seenRowsFadeOnTheNextRefresh() async {
        let svc = FakeBeerService()
        var clock = Date(timeIntervalSince1970: 1_000_000)
        let store = InMemorySeenStore()
        let vm = HomeViewModel(service: svc, seenStore: store, now: { clock })
        let running = await startAndWaitForSubscription(vm, svc)

        let mine = makeBeer("a", createdAt: 999_000, owner: "u2")
        let theirs = makeBeer("b", createdAt: 999_500, owner: "u3")
        svc.feedContinuation?.yield([mine, theirs])
        await Task.yield(); await Task.yield()
        #expect(vm.feed.count == 2)

        // Only "b" is marked seen; "a" is never looked at.
        store.markSeen(ids: ["b"], at: clock)
        clock = clock.addingTimeInterval(2 * 3600 + 1)
        vm.refreshVisibility()
        #expect(vm.feed.map(\.id) == ["a"])
        running.cancel(); await running.value
    }

    @Test @MainActor func markVisibleKeepsTheFirstTimeSeen() async {
        let svc = FakeBeerService()
        var clock = Date(timeIntervalSince1970: 1_000_000)
        let store = InMemorySeenStore()
        let vm = HomeViewModel(service: svc, seenStore: store, now: { clock })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("a", createdAt: 999_000, owner: "u2")])
        await Task.yield(); await Task.yield()

        vm.markVisibleAsSeen()
        let first = store.all["a"]
        clock = clock.addingTimeInterval(600)
        vm.markVisibleAsSeen()          // still on screen ten minutes later
        #expect(store.all["a"] == first)   // the clock did not restart
        running.cancel(); await running.value
    }

    @Test @MainActor func forgettingDropsIdsThatLeftTheSnapshot() async {
        let svc = FakeBeerService()
        let clock = Date(timeIntervalSince1970: 1_000_000)
        let store = InMemorySeenStore(["gone": clock])
        let vm = HomeViewModel(service: svc, seenStore: store, now: { clock })
        let running = await startAndWaitForSubscription(vm, svc)
        svc.feedContinuation?.yield([makeBeer("a", createdAt: 999_000, owner: "u2")])
        await Task.yield(); await Task.yield()
        #expect(store.all["gone"] == nil)
        running.cancel(); await running.value
    }
}

