import Foundation

// Drinks come in families (Tim, 2026-12-19, voice memo: "bier, wijn, sterk,
// cocktails, shots" across, "witbier, blond bier" up and down). The family is
// the horizontal axis of the picker, the drink the vertical one. On the wire a
// beer doc carries both the old ten-value `drink` (the glass an app from before
// families should draw) and the new `variant` (the exact drink).

/// The horizontal axis: what kind of thing is in your hand.
public enum DrinkFamily: String, CaseIterable, Codable, Sendable {
    case beer, wine, spirits, cocktails, shots, zero

    /// The families the picker shows: those with a drink in them. `.zero`
    /// stays in the enum for docs that name it, but has no pickable drink.
    public static var pickable: [DrinkFamily] { allCases.filter { !DrinkCatalog.drinks(in: $0).isEmpty } }

    public var label: String {
        switch self {
        case .beer: return "Beer"
        case .wine: return "Wine"
        case .spirits: return "Spirits"
        case .cocktails: return "Cocktails"
        case .shots: return "Shots"
        case .zero: return "Zero"
        }
    }
    /// The one emoji a push title ends with for this family.
    public var emoji: String {
        switch self {
        case .beer: return "🍺"
        case .wine: return "🍷"
        case .spirits: return "🥃"
        case .cocktails: return "🍸"
        case .shots: return "🥂"
        case .zero: return "🥤"
        }
    }
}

/// The silhouette the app draws. Seventeen shapes serve every drink; the ones
/// that existed before families keep their geometry. The Dutch pils glasses
/// (Tim, 2026-12-21: "een fluitje en een vaasje, dit lijkt op een plastic
/// stadion bierglas") replaced the tapered cup: a vaasje is the 25 cl bar
/// glass, a fluitje the tall slim 20 cl one.
public enum GlassShape: String, CaseIterable, Sendable {
    case vaasje, fluitje, pint, stein, chalice, tulip, wine, flute, martini, tumbler, bottle
    case weizen, shot, highball
    /// Three more stemmed beer glasses (Tim, 2026-12-21: "ik zie veel dezelfde"):
    /// the Duvel-style tulp for a tripel, the round bolleke for a special, the
    /// angular teku for an IPA. No two beers share a glass now.
    case tulp, bolleke, teku

    /// The `drink` value an app from before families reads for this shape:
    /// the shape itself when it had one, else the closest old glass.
    public var legacyKind: DrinkKind {
        switch self {
        case .vaasje, .fluitje: return .pils
        case .pint: return .pint
        case .stein: return .stein
        case .chalice, .tulp, .bolleke: return .special
        case .teku: return .pint
        case .tulip: return .stout
        case .wine: return .wine
        case .flute: return .bubbles
        case .martini: return .cocktail
        case .tumbler, .shot: return .whisky
        case .bottle: return .babymilk
        case .weizen: return .pils
        case .highball: return .pint
        }
    }
}

/// The colour of what is in the glass, as a token; the app maps each to a
/// scheme-aware colour (DESIGN.md `liquid-*`).
public enum Liquid: String, CaseIterable, Sendable {
    case amber, copper, hazy, blond, special, stout
    case red, white, rose, orange, bubbles
    case whisky, clear, gold, green
    case cola, water, milk
}

/// One drink you can log: how it is named, drawn and announced.
public struct Drink: Hashable, Identifiable, Sendable {
    /// The wire id (`variant` on the beer doc), rules-pinned.
    public let id: String
    public let family: DrinkFamily
    public let label: String
    /// "Tim is having \(pushPhrase)".
    public let pushPhrase: String
    public let glass: GlassShape
    public let liquid: Liquid
    /// False for ids kept only so docs from before families still name
    /// their drink; those never show in the picker.
    public let inPicker: Bool

    public init(id: String, family: DrinkFamily, label: String, pushPhrase: String,
                glass: GlassShape, liquid: Liquid, inPicker: Bool = true) {
        self.id = id; self.family = family; self.label = label; self.pushPhrase = pushPhrase
        self.glass = glass; self.liquid = liquid; self.inPicker = inPicker
    }

    /// Beers wear a head; nothing else does.
    public var hasHead: Bool { family == .beer }
    /// The ten-value `drink` written next to `variant`.
    public var legacyKind: DrinkKind { glass.legacyKind }
}

/// Every drink, in the order the picker shows them. Tim's starting list
/// (2026-12-19), with no two drinks in one family drawn alike (same glass and
/// liquid), so a swipe always changes what you see. The ids are also pinned in firestore.rules and in
/// functions/src/drinks.ts, and a test keeps the three in step.
public enum DrinkCatalog {
    public static let all: [Drink] = [
        // Beer, in the order you would meet them at a bar.
        Drink(id: "pils", family: .beer, label: "Pils", pushPhrase: "a pils", glass: .vaasje, liquid: .amber),
        Drink(id: "fluitje", family: .beer, label: "Fluitje", pushPhrase: "a fluitje", glass: .fluitje, liquid: .amber),
        Drink(id: "witbier", family: .beer, label: "Witbier", pushPhrase: "a witbier", glass: .weizen, liquid: .hazy),
        Drink(id: "blond", family: .beer, label: "Blond", pushPhrase: "a blond", glass: .chalice, liquid: .blond),
        Drink(id: "tripel", family: .beer, label: "Tripel", pushPhrase: "a tripel", glass: .tulp, liquid: .gold),
        Drink(id: "ipa", family: .beer, label: "IPA", pushPhrase: "an IPA", glass: .teku, liquid: .orange),
        Drink(id: "stout", family: .beer, label: "Guinness", pushPhrase: "a Guinness", glass: .tulip, liquid: .stout),
        Drink(id: "special", family: .beer, label: "Special beer", pushPhrase: "a special beer", glass: .bolleke, liquid: .special),
        Drink(id: "pint", family: .beer, label: "Pint", pushPhrase: "a pint", glass: .pint, liquid: .copper),
        Drink(id: "stein", family: .beer, label: "Stein", pushPhrase: "a stein", glass: .stein, liquid: .amber),
        // Wine.
        Drink(id: "red", family: .wine, label: "Red wine", pushPhrase: "a glass of red", glass: .wine, liquid: .red),
        Drink(id: "white", family: .wine, label: "White wine", pushPhrase: "a glass of white", glass: .wine, liquid: .white),
        Drink(id: "rose", family: .wine, label: "Rosé", pushPhrase: "a glass of rosé", glass: .wine, liquid: .rose),
        Drink(id: "orange", family: .wine, label: "Orange wine", pushPhrase: "a glass of orange wine", glass: .wine, liquid: .orange),
        Drink(id: "bubbles", family: .wine, label: "Bubbles", pushPhrase: "bubbles", glass: .flute, liquid: .bubbles),
        // Before families "wine" was the one wine; old docs still say it.
        Drink(id: "wine", family: .wine, label: "Wine", pushPhrase: "a glass of wine", glass: .wine, liquid: .red, inPicker: false),
        // Spirits.
        Drink(id: "whisky", family: .spirits, label: "Whisky", pushPhrase: "a whisky", glass: .tumbler, liquid: .whisky),
        Drink(id: "rum", family: .spirits, label: "Rum", pushPhrase: "a rum", glass: .tumbler, liquid: .cola),
        Drink(id: "gin", family: .spirits, label: "Gin", pushPhrase: "a gin", glass: .tumbler, liquid: .clear),
        Drink(id: "jenever", family: .spirits, label: "Jenever", pushPhrase: "a jenever", glass: .shot, liquid: .clear),
        Drink(id: "cognac", family: .spirits, label: "Cognac", pushPhrase: "a cognac", glass: .tumbler, liquid: .special),
        // Cocktails.
        Drink(id: "cocktail", family: .cocktails, label: "Cocktail", pushPhrase: "a cocktail", glass: .martini, liquid: .green),
        Drink(id: "spritz", family: .cocktails, label: "Aperol spritz", pushPhrase: "an Aperol spritz", glass: .wine, liquid: .orange),
        Drink(id: "gintonic", family: .cocktails, label: "Gin tonic", pushPhrase: "a gin tonic", glass: .highball, liquid: .clear),
        Drink(id: "mojito", family: .cocktails, label: "Mojito", pushPhrase: "a mojito", glass: .highball, liquid: .green),
        Drink(id: "margarita", family: .cocktails, label: "Margarita", pushPhrase: "a margarita", glass: .martini, liquid: .gold),
        // Shots.
        Drink(id: "tequila", family: .shots, label: "Tequila", pushPhrase: "a shot of tequila", glass: .shot, liquid: .gold),
        Drink(id: "sambuca", family: .shots, label: "Sambuca", pushPhrase: "a shot of sambuca", glass: .shot, liquid: .clear),
        Drink(id: "vodka", family: .shots, label: "Vodka", pushPhrase: "a shot of vodka", glass: .shot, liquid: .water),
        Drink(id: "jagermeister", family: .shots, label: "Jägermeister", pushPhrase: "a Jägermeister", glass: .shot, liquid: .cola),
        // Gijs (2026-12-19): "salmari (dropshot), wodka, sambucca, tequila, limoncello".
        Drink(id: "salmari", family: .shots, label: "Salmari", pushPhrase: "a dropshot", glass: .shot, liquid: .stout),
        Drink(id: "limoncello", family: .shots, label: "Limoncello", pushPhrase: "a limoncello", glass: .shot, liquid: .blond),
        // Zero: the ones without alcohol, the baby bottle last (Tim, 2026-12-19:
        // "bij zero de babyfles onderaan").
        // Zero-alcohol drinks left the picker (Tim, 2026-12-21: "haal alle zero's
        // weg"); the ids stay so old docs still name a drink.
        Drink(id: "water", family: .zero, label: "Water", pushPhrase: "a glass of water", glass: .highball, liquid: .water, inPicker: false),
        Drink(id: "cola", family: .zero, label: "Cola", pushPhrase: "a cola", glass: .highball, liquid: .cola, inPicker: false),
        Drink(id: "babymilk", family: .zero, label: "Baby bottle", pushPhrase: "a baby bottle", glass: .bottle, liquid: .milk, inPicker: false),
    ]

    private static let byId: [String: Drink] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Every wire id, picker or not: what the rules and the functions must list.
    public static var ids: [String] { all.map(\.id) }

    public static func drink(id: String) -> Drink? { byId[id] }

    /// The drinks a family offers, in picker order.
    public static func drinks(in family: DrinkFamily) -> [Drink] {
        all.filter { $0.family == family && $0.inPicker }
    }

    /// The first drink of a family: where the vertical swipe starts.
    public static func first(in family: DrinkFamily) -> Drink { drinks(in: family)[0] }

    /// What a doc from before families meant: the ten old `drink` values are
    /// all ids in the catalogue.
    public static func legacy(_ kind: DrinkKind) -> Drink { byId[kind.rawValue]! }

    /// The drink a beer doc names: `variant` when it is one we know, else the
    /// old `drink` field. An app older than a variant it meets falls back to
    /// the glass the writer chose for it.
    public static func resolve(variant: String?, drink: DrinkKind) -> Drink {
        if let variant, let known = byId[variant] { return known }
        return legacy(drink)
    }

    /// The glass to show before anyone has picked anything.
    public static let `default`: Drink = legacy(.pils)
}
