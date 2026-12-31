import Foundation
import Testing
@testable import BeerKit

@Suite struct ModelTests {
    @Test func everyDrinkKindHasCopyAndRoundTrips() throws {
        #expect(DrinkKind.allCases.count == 10)
        #expect(DrinkKind.allCases.last == .babymilk)
        for kind in DrinkKind.allCases {
            #expect(!kind.label.isEmpty)
            #expect(!kind.emoji.isEmpty)
            #expect(kind.pushPhrase.hasPrefix("a ") || kind == .bubbles)
            let data = try JSONEncoder().encode(kind)
            #expect(try JSONDecoder().decode(DrinkKind.self, from: data) == kind)
        }
        // The wire value is what firestore.rules pins.
        #expect(DrinkKind.babymilk.rawValue == "babymilk")
        #expect(DrinkKind.babymilk.pushPhrase == "a baby bottle")
    }
    @Test func catalogueCoversEveryFamilyAndEveryOldGlass() {
        // Five pickable families across, each with at least two drinks to swipe between.
        for family in DrinkFamily.pickable {
            #expect(DrinkCatalog.drinks(in: family).count >= 2, "\(family)")
            #expect(DrinkCatalog.drinks(in: family).allSatisfy { $0.family == family })
        }
        // No two drinks share an id, and every id is a plain lowercase word.
        #expect(Set(DrinkCatalog.ids).count == DrinkCatalog.ids.count)
        for drink in DrinkCatalog.all {
            #expect(drink.id.range(of: "^[a-z]{2,20}$", options: .regularExpression) != nil, "\(drink.id)")
            #expect(!drink.label.isEmpty)
            #expect(drink.pushPhrase.hasPrefix("a ") || drink.pushPhrase.hasPrefix("an ") || drink.id == "bubbles", "\(drink.id)")
            #expect(drink.hasHead == (drink.family == .beer))
        }
        // Every old `drink` value is a catalogue id, so old docs still name a drink.
        for kind in DrinkKind.allCases {
            #expect(DrinkCatalog.legacy(kind).id == kind.rawValue)
            #expect(DrinkCatalog.legacy(kind).label == kind.label)
        }
        #expect(DrinkCatalog.drink(id: "wine")?.inPicker == false)
        #expect(DrinkCatalog.first(in: .beer).id == "pils")
        #expect(DrinkCatalog.drinks(in: .zero).isEmpty)          // zero-alcohol drinks are off the picker
        #expect(DrinkCatalog.drink(id: "babymilk")?.inPicker == false)
        #expect(DrinkFamily.pickable == [.beer, .wine, .spirits, .cocktails, .shots])
        #expect(DrinkCatalog.drink(id: "stout")?.family == .beer)
    }

    @Test func servedResolvesVariantFirstThenTheOldGlass() {
        let base = BeerLog(id: "b", ownerUid: "u", ownerName: "Tim", createdAt: Date(), expiresAt: Date(), hasPhoto: false)
        var b = base
        b.drink = .pils; b.variant = "witbier"
        #expect(b.served.id == "witbier")
        // A variant this app does not know yet: the writer's stand-in glass wins.
        b.variant = "mead"
        #expect(b.served.id == "pils")
        b.variant = nil; b.drink = .wine
        #expect(b.served.label == "Wine")
        // Every new shape writes an old glass an older app can draw.
        for drink in DrinkCatalog.all {
            #expect(DrinkKind.allCases.contains(drink.legacyKind))
        }
        #expect(DrinkCatalog.drink(id: "tequila")?.legacyKind == .whisky)
        #expect(DrinkCatalog.drink(id: "witbier")?.legacyKind == .pils)
    }

    /// The three lists that must agree: the catalogue here, the `variant`
    /// enum in firestore.rules and the phrase table in functions/src/drinks.ts.
    @Test func catalogueIdsMatchRulesAndFunctions() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let rules = try String(contentsOf: root.appendingPathComponent("firestore.rules"), encoding: .utf8)
        let functions = try String(contentsOf: root.appendingPathComponent("functions/src/drinks.ts"), encoding: .utf8)
        func quoted(_ text: String, after marker: String) -> [String] {
            guard let range = text.range(of: marker) else { return [] }
            let tail = text[range.upperBound...]
            guard let close = tail.firstIndex(of: "]") else { return [] }
            return tail[..<close].split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).trimmingCharacters(in: CharacterSet(charactersIn: "'\""))
            }.filter { !$0.isEmpty }
        }
        let rulesIds = quoted(rules, after: "request.resource.data.variant in [")
        let functionIds = quoted(functions, after: "export const DRINK_IDS = [")
        #expect(rulesIds.count == DrinkCatalog.ids.count)
        #expect(Set(rulesIds) == Set(DrinkCatalog.ids), "rules: \(Set(DrinkCatalog.ids).symmetricDifference(rulesIds))")
        #expect(functionIds == DrinkCatalog.ids, "functions: \(Set(DrinkCatalog.ids).symmetricDifference(functionIds))")
    }

    @Test func beerLogRoundTripsJSON() throws {
        let log = BeerLog(id: "b1", ownerUid: "u1", ownerName: "Tim",
                          createdAt: Date(timeIntervalSince1970: 1000),
                          expiresAt: Date(timeIntervalSince1970: 1000 + 86400),
                          hasPhoto: true, cheersCount: 2)
        let data = try JSONEncoder().encode(log)
        #expect(try JSONDecoder().decode(BeerLog.self, from: data) == log)
    }
    @Test func expiryIsTheOneDayHardCap() {
        let created = Date(timeIntervalSince1970: 0)
        #expect(BeerLog.expiry(from: created) == created.addingTimeInterval(24 * 3600))
        #expect(BeerLog.lifetime == 24 * 3600)
        #expect(BeerLog.seenLifetime == 2 * 3600)
    }

    @Test func anUnseenDrinkStaysAndASeenOneFadesAfterTwoHours() {
        let t0 = Date(timeIntervalSince1970: 0)
        let beer = BeerLog(id: "b", ownerUid: "u", ownerName: "u", createdAt: t0,
                           expiresAt: BeerLog.expiry(from: t0), hasPhoto: false)
        // Never seen: still there twenty hours on.
        #expect(!beer.hasFaded(seenAt: nil, now: t0.addingTimeInterval(20 * 3600)))
        // Seen at t0: gone at two hours, there at one.
        #expect(!beer.hasFaded(seenAt: t0, now: t0.addingTimeInterval(3600)))
        #expect(beer.hasFaded(seenAt: t0, now: t0.addingTimeInterval(2 * 3600)))
        // Seen late still gets its full two hours, but never past the hard cap.
        let late = t0.addingTimeInterval(23 * 3600)
        #expect(!beer.hasFaded(seenAt: late, now: late.addingTimeInterval(1800)))
        #expect(beer.hasFaded(seenAt: late, now: t0.addingTimeInterval(24 * 3600)))
    }

    @Test func latestPerOwnerHonoursTheSeenClock() {
        let t0 = Date(timeIntervalSince1970: 0)
        func b(_ id: String, _ owner: String, at s: TimeInterval) -> BeerLog {
            BeerLog(id: id, ownerUid: owner, ownerName: owner,
                    createdAt: t0.addingTimeInterval(s),
                    expiresAt: t0.addingTimeInterval(s + 24 * 3600), hasPhoto: false)
        }
        let now = t0.addingTimeInterval(5 * 3600)
        let logs = [b("seen", "a", at: 0), b("unseen", "b", at: 60)]
        // a's drink was seen three hours ago, b's never.
        let shown = BeerLog.latestPerOwner(logs, now: now,
                                           seenAt: ["seen": t0.addingTimeInterval(2 * 3600)])
        #expect(shown.map(\.id) == ["unseen"])
    }

    @Test func latestPerOwnerKeepsOneLiveDrinkPerPerson() {
        func beer(_ id: String, _ owner: String, at t: TimeInterval, life: TimeInterval = 3600) -> BeerLog {
            BeerLog(id: id, ownerUid: owner, ownerName: owner, createdAt: Date(timeIntervalSince1970: t),
                    expiresAt: Date(timeIntervalSince1970: t + life), hasPhoto: false)
        }
        let now = Date(timeIntervalSince1970: 10_000)
        let logs = [
            beer("a1", "a", at: 6_500),          // superseded by a2
            beer("a2", "a", at: 7_000),
            beer("b1", "b", at: 9_000),
            beer("c1", "c", at: 2_000, life: 1_000), // expired
            beer("a3", "a", at: 6_000, life: 1_000), // newest of a, but expired
        ]
        let shown = BeerLog.latestPerOwner(logs, now: now)
        #expect(shown.map(\.id) == ["b1", "a2"])
    }

    @Test func reactionsListCheersThenRepliesSortedByName() {
        let beer = BeerLog(
            id: "b1", ownerUid: "me", ownerName: "Me",
            createdAt: Date(timeIntervalSince1970: 0),
            expiresAt: Date(timeIntervalSince1970: 3600), hasPhoto: false, cheersCount: 3,
            replies: ["u4": "🏃", "u5": "😩"],
            cheersBy: ["u2": "Menno", "u1": "daan", "u3": "Joost"],
            replyNames: ["u4": "Gijs"]   // u5's name never mirrored
        )
        let r = beer.reactions
        #expect(r.cheers.map(\.name) == ["daan", "Joost", "Menno"])   // case-insensitive
        #expect(r.cheers.allSatisfy { $0.reply == nil })
        #expect(r.replies.map(\.name) == ["a mate", "Gijs"])          // fallback sorts as its name
        #expect(r.replies.map(\.reply) == ["😩", "🏃"])
        #expect(r.cheersCount == 3)
        #expect(!r.isEmpty)
    }

    @Test func reactionsAreEmptyWithoutMirrors() {
        let beer = BeerLog(id: "b1", ownerUid: "me", ownerName: "Me",
                           createdAt: Date(timeIntervalSince1970: 0),
                           expiresAt: Date(timeIntervalSince1970: 3600), hasPhoto: false,
                           cheersCount: 2)   // counter ahead of the names
        #expect(beer.reactions.isEmpty)
        #expect(beer.reactions.cheersCount == 0)
    }

    @Test func reactionNormalizes() {
        #expect(Reaction.normalize("  🔥 ") == "🔥")
        #expect(Reaction.normalize("lekker  man\n") == "lekker man")
        #expect(Reaction.normalize("   ") == nil)
        #expect(Reaction.normalize(String(repeating: "x", count: 40))?.count == 24)
        #expect(Reaction.isAllEmoji("🔥🎉"))
    }

    @Test func notificationReactionLandsOnTheLiveDrink() {
        let t0 = Date(timeIntervalSince1970: 1_000)
        func beer(_ id: String, _ offset: TimeInterval) -> BeerLog {
            BeerLog(id: id, ownerUid: "gijs", ownerName: "Gijs", createdAt: t0 + offset,
                    expiresAt: t0 + 7200, hasPhoto: false)
        }
        // Named drink still live: stays on it, even when a newer one exists.
        #expect(ReactionTarget.resolve(requested: "a", live: [beer("a", 0), beer("b", 60)]) == .beer(id: "a"))
        // Named drink superseded: the newest live one of that person.
        #expect(ReactionTarget.resolve(requested: "a", live: [beer("c", 120), beer("b", 60)]) == .beer(id: "c"))
        // Nothing live: gone.
        #expect(ReactionTarget.resolve(requested: "a", live: []) == .gone)
        #expect(!Reaction.isAllEmoji("lekker"))
        // Emoji stay whole; words are clipped so a row cannot be pushed apart.
        #expect(Reaction.short("🔥") == "🔥")
        #expect(Reaction.short("kom janne nu") == "kom janne nu")      // exactly at the limit
        #expect(Reaction.short("kom janne nu!!") == "kom janne n…")
        #expect(Reaction.presets.count == 6)
    }

    @Test func reactionTalliesRankByCountThenName() {
        let beer = BeerLog(id: "b", ownerUid: "u", ownerName: "u",
                           createdAt: Date(timeIntervalSince1970: 0),
                           expiresAt: Date(timeIntervalSince1970: 3600), hasPhoto: false,
                           replies: ["a": "🔥", "b": "🔥", "c": "😂", "d": "lekker"])
        let tallies = beer.reactionTallies
        #expect(tallies.first?.reaction == "🔥")
        #expect(tallies.first?.count == 2)
        // Ties fall back to the reaction itself, so the order never wobbles.
        #expect(tallies.dropFirst().map(\.reaction) == ["lekker", "😂"])
    }

    @Test func captionNormalizes() {
        #expect(Caption.normalize("  eindelijk vrijdag 🍻  ") == "eindelijk vrijdag 🍻")
        #expect(Caption.normalize("   \n  \n ") == nil)
        #expect(Caption.normalize("") == nil)
        // Blank lines top and bottom go; a break in the middle is kept.
        #expect(Caption.normalize("\na\n\nb\n") == "a\n\nb")
        // Caps: three lines, eighty characters.
        #expect(Caption.normalize("a\nb\nc\nd") == "a\nb\nc")
        #expect(Caption.normalize(String(repeating: "x", count: 100))?.count == 80)
        #expect(Caption.clampWhileTyping("a\nb\nc\nd") == "a\nb\nc")
        #expect(Caption.clampWhileTyping(String(repeating: "x", count: 90)).count == 80)
    }

    @Test func captionLayoutStaysOnThePhoto() {
        let size = CGSize(width: 810, height: 1080)
        // Dragged off the top: the strip is pushed back fully onto the photo.
        let high = CaptionLayout(lineCount: 1, centre: -0.5)
        #expect(high.stripTop >= 0)
        let low = CaptionLayout(lineCount: 3, centre: 1.5)
        #expect(low.stripTop + low.stripHeight <= 1.0001)
        // More lines, taller strip; the type size does not change.
        let one = CaptionLayout(lineCount: 1, centre: 0.5)
        let three = CaptionLayout(lineCount: 3, centre: 0.5)
        #expect(three.stripHeight > one.stripHeight)
        #expect(three.fontSize(in: size) == one.fontSize(in: size))
        // Full width, and the type scales with the photo.
        #expect(one.stripRect(in: size).width == size.width)
        #expect(one.fontSize(in: size) > one.fontSize(in: CGSize(width: 405, height: 540)))
        #expect(CaptionLayout.stripOpacity == 0.5)
    }

    @Test func clampPlaceStaysWithinTheRulesLimit() {
        // Short names are left alone.
        #expect(BeerLog.clampPlace("Café De Zon") == "Café De Zon")
        #expect(BeerLog.clampPlace("") == "")
        // Plain ASCII: cut at the limit, one scalar per Character.
        let long = String(repeating: "x", count: 100)
        #expect(BeerLog.clampPlace(long) == String(repeating: "x", count: BeerLog.placeMaxLength))
        // What firestore.rules counts is scalars, so 60 two-scalar flags must
        // come back well under 60 Characters — and never split mid-flag.
        let flags = String(repeating: "🇳🇱", count: BeerLog.placeMaxLength)
        let clamped = BeerLog.clampPlace(flags)
        #expect(clamped.unicodeScalars.count <= BeerLog.placeMaxLength)
        #expect(clamped == String(repeating: "🇳🇱", count: BeerLog.placeMaxLength / 2))
        // A grapheme that does not fit whole is dropped whole.
        let family = "👨‍👩‍👧‍👦"
        #expect(BeerLog.clampPlace(String(repeating: family, count: 10)).unicodeScalars.count
                    <= BeerLog.placeMaxLength)
    }

    @Test func placeNameDropsTheStreetRatherThanCutIt() {
        #expect(BeerLog.placeName("Café De Zon", street: "Prinsengracht 12")
                    == "Café De Zon · Prinsengracht 12")
        #expect(BeerLog.placeName("Café De Zon", street: nil) == "Café De Zon")
        // Already in the name: no point repeating it.
        #expect(BeerLog.placeName("Prinsengracht 12 Bar", street: "Prinsengracht 12")
                    == "Prinsengracht 12 Bar")
        // Over the limit the street goes entirely, not half of it.
        let longName = String(repeating: "y", count: 55)
        #expect(BeerLog.placeName(longName, street: "Prinsengracht 12") == longName)
        // And a name that is itself too long is still clamped.
        let tooLong = String(repeating: "z", count: 80)
        #expect(BeerLog.placeName(tooLong, street: "Prinsengracht 12").unicodeScalars.count
                    == BeerLog.placeMaxLength)
    }

    @Test func displayNameNormalizes() {
        #expect(DisplayName.normalize("  Timmy   J\n") == "Timmy J")
        #expect(DisplayName.normalize("   ") == nil)
        #expect(DisplayName.normalize(String(repeating: "x", count: 31)) == nil)
        #expect(DisplayName.normalize(String(repeating: "x", count: 30)) != nil)
    }
}

@Suite struct VersionGateTests {
    @Test func blocksOnlyBelowTheFloor() {
        #expect(VersionGate.isSupported(build: "37", minimum: 37))
        #expect(VersionGate.isSupported(build: "38", minimum: 37))
        #expect(!VersionGate.isSupported(build: "36", minimum: 37))
        #expect(!VersionGate.isSupported(build: "1", minimum: 37))
    }
    @Test func failsOpenOnAnythingItCannotRead() {
        // No config yet, no build string, or a build this code cannot parse:
        // never brick the app over a read that did not land.
        #expect(VersionGate.isSupported(build: "37", minimum: nil))
        #expect(VersionGate.isSupported(build: nil, minimum: 37))
        #expect(VersionGate.isSupported(build: "nonsense", minimum: 37))
    }
    @Test func acceptsADottedBuildString() {
        #expect(VersionGate.isSupported(build: "37.2", minimum: 37))
        #expect(!VersionGate.isSupported(build: "36.9", minimum: 37))
    }
}
