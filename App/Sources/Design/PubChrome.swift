import BeerKit
import SwiftUI

// The green chrome from Gijs's mockup (WhatsApp, 2026-12-21): a dark green
// ground, round chrome buttons, the PUBDATES badge, the cream coaster with
// "PUBDATES · TAP TO POUR" written round it, a floating four-tab bar and a
// map card with the mates' pins. Taken over one to one (Tim: "gewoon exact
// overnemen wat Gijs had gemaakt").

// MARK: - Round chrome button

/// The round buttons of the header: plus, search, profile.
struct ChromeButtonStyle: ButtonStyle {
    var size: CGFloat = 52
    var fill: Color = Theme.chrome
    var ink: Color = Theme.label
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.40, weight: .semibold))
            .foregroundStyle(ink)
            .frame(width: size, height: size)
            .background(fill, in: Circle())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(Theme.quick, value: configuration.isPressed)
    }
}

// MARK: - Badge

/// "PUBDATES" with a small glass on a cream dot, in a tilted rounded frame.
struct PubBadge: View {
    var body: some View {
        HStack(spacing: 8) {
            // One line, always: on a 390 pt phone the word has 150 pt.
            Text("PUBDATES")
                .font(.system(size: 20, weight: .heavy, design: .rounded))
                .tracking(0.6)
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(Theme.label)
            Circle()
                .fill(Theme.cream)
                .frame(width: 34, height: 34)
                .overlay {
                    DrinkGlassArt(drink: DrinkCatalog.default, level: 0, size: 28)
                }
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .frame(height: 52)
        .fixedSize()
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.chrome.opacity(0.35))
        )
        // A sticker: two lines round it, a thick one outside and a hairline inside.
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.mint, lineWidth: 2.5)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Theme.mint.opacity(0.7), lineWidth: 1)
                .padding(4)
        )
        .rotationEffect(.degrees(-3))
        .accessibilityHidden(true)
    }
}

// MARK: - Coaster

/// The text that runs round the coaster: one glyph at a time, each rotated
/// to its spot on the circle, as on a printed beer mat.
struct CoasterText: View {
    let text: String
    let radius: CGFloat
    let fontSize: CGFloat
    var color: Color = Theme.coasterInk

    var body: some View {
        let chars = Array(text)
        let count = max(chars.count, 1)
        ZStack {
            ForEach(Array(chars.enumerated()), id: \.offset) { index, char in
                Text(String(char))
                    .font(.system(size: fontSize, weight: .bold, design: .rounded))
                    .foregroundStyle(color)
                    .offset(y: -radius)
                    .rotationEffect(.degrees(Double(index) / Double(count) * 360 - 90))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The cream beer mat the glass stands on: a cream disc with a soft shadow,
/// the words round the edge, a dashed ring, and a paper-white centre.
struct CoasterBackground: View {
    let diameter: CGFloat
    var body: some View {
        ZStack {
            // The shadow is the disc's own, outside its clip (DrinkHeroView).
            Circle()
                .fill(Theme.cream)
            CoasterText(text: "PUBDATES · TAP TO POUR · PUBDATES · TAP TO POUR · ",
                        radius: diameter * 0.425, fontSize: diameter * 0.052)
            Circle()
                .strokeBorder(Theme.coasterRing, style: StrokeStyle(lineWidth: max(1.5, diameter * 0.009), dash: [diameter * 0.02, diameter * 0.016]))
                .frame(width: diameter * 0.76, height: diameter * 0.76)
            Circle()
                .fill(Theme.paper)
                .frame(width: diameter * 0.70, height: diameter * 0.70)
        }
        .frame(width: diameter, height: diameter)
    }
}

// MARK: - Tab bar

enum PubTab: Hashable, CaseIterable {
    case beers, feed, friends, map, groups

    var label: String {
        switch self {
        case .beers: return "Beers"
        case .feed: return "Feed"
        case .friends: return "Mates"
        case .map: return "Map"
        case .groups: return "Groups"
        }
    }
    var symbol: String {
        switch self {
        case .beers: return "mug"
        case .feed: return "text.bubble"
        case .friends: return "person.2"
        case .map: return "map"
        case .groups: return "trophy"
        }
    }
    var identifier: String {
        switch self {
        case .beers: return "tab.beers"
        case .feed: return "tab.feed"
        case .friends: return "tab.mates"
        case .map: return "tab.map"
        case .groups: return "tab.groups"
        }
    }
}

/// The floating tab bar of the mockup: a dark green slab with rounded ends,
/// the current tab on a darker rounded square. Five tabs since 2026-12-23
/// (Feed between Beers and Mates). `badges` puts an amber count on a tab's
/// icon: the Feed tab carries the photos still to view.
struct PubTabBar: View {
    @Binding var selected: PubTab
    var badges: [PubTab: Int] = [:]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(PubTab.allCases, id: \.self) { tab in
                Button {
                    if selected != tab { Haptics.light() }
                    selected = tab
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 20, weight: .semibold))
                            .overlay(alignment: .topTrailing) {
                                if let n = badges[tab], n > 0 {
                                    Text(n > 9 ? "9+" : "\(n)")
                                        .font(.system(size: 11, weight: .bold, design: .rounded))
                                        .foregroundStyle(Theme.onAccent)
                                        .padding(.horizontal, 5)
                                        .frame(minWidth: 18, minHeight: 18)
                                        .background(Theme.accent, in: Capsule())
                                        .offset(x: 12, y: -8)
                                        .accessibilityHidden(true)
                                }
                            }
                        Text(tab.label)
                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                    }
                    .foregroundStyle(Theme.label)
                    .frame(maxWidth: .infinity)
                    .frame(height: 60)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(selected == tab ? Theme.tabActive : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel((badges[tab] ?? 0) > 0 ? "\(tab.label), \(badges[tab]!) to view" : tab.label)
                .accessibilityAddTraits(selected == tab ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier(tab.identifier)
            }
        }
        .padding(6)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(Theme.tabBar)
                .shadow(color: .black.opacity(0.30), radius: 14, y: 6)
        )
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tabbar")
    }
}

// MARK: - Map card

/// The map under the hero, drawn like Gijs's mockup: a dark green ground with
/// light green streets sketched across it, the mates' pins placed on it by
/// their real coordinates, and a yellow dot for you. Not Apple's map: the
/// streets are an illustration, the positions are true to each other.
/// The whole card is a button to the Map tab.
struct HomeMapCard: View {
    let beers: [BeerLog]
    let myUid: String
    let now: Date
    let height: CGFloat

    private struct Pin: Identifiable {
        let id: String
        let beer: BeerLog
        let latitude: Double
        let longitude: Double
    }

    private var pins: [Pin] {
        beers.compactMap { beer in
            guard let c = beer.placeCoordinate else { return nil }
            return Pin(id: beer.id, beer: beer, latitude: c.latitude, longitude: c.longitude)
        }
    }

    var body: some View {
        let pins = self.pins
        return GeometryReader { proxy in
            let size = proxy.size
            let places = Self.place(pins, in: size)
            ZStack {
                SketchStreets()
                // You: a yellow dot with a soft glow, at your own drink's place or
                // the middle of the card.
                let me = pins.first(where: { $0.beer.ownerUid == myUid }).flatMap { places[$0.id] }
                    ?? CGPoint(x: size.width * 0.48, y: size.height * 0.42)
                Circle()
                    .fill(Theme.accent.opacity(0.28))
                    .frame(width: 44, height: 44)
                    .position(me)
                Circle()
                    .fill(Theme.accent)
                    .frame(width: 18, height: 18)
                    .overlay(Circle().strokeBorder(Theme.paper, lineWidth: 3))
                    .position(me)
                ForEach(pins) { pin in
                    if pin.beer.ownerUid != myUid, let point = places[pin.id] {
                        pinView(pin.beer)
                            .position(x: point.x, y: point.y + 18)
                    }
                }
                if pins.isEmpty {
                    Text("Mates with their place on show land here")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.labelSecondary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 32)
                        .background(Theme.pill, in: Capsule())
                        .position(x: size.width / 2, y: size.height * 0.68)
                }
            }
        }
        .frame(height: height)
        .background(Theme.mapGround)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 28, bottomLeadingRadius: 0,
                                          bottomTrailingRadius: 0, topTrailingRadius: 28, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.light()
            NotificationCenter.default.post(name: .pubDatesSwitchToMap, object: nil)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Map of where your mates are drinking")
        .accessibilityHint("Opens the Map tab")
        .accessibilityIdentifier("home.mapCard")
    }

    /// Where each pin lands: the pins' bounding box, a quarter of margin all
    /// round, fitted to the card. One pin stands a little left of centre, so
    /// the yellow dot has room.
    private static func place(_ pins: [Pin], in size: CGSize) -> [String: CGPoint] {
        guard !pins.isEmpty else { return [:] }
        let lats = pins.map(\.latitude), lons = pins.map(\.longitude)
        var minLat = lats.min()!, maxLat = lats.max()!, minLon = lons.min()!, maxLon = lons.max()!
        // Never zoom in past a street or two.
        let floorSpan = 0.012
        if maxLat - minLat < floorSpan { let c = (minLat + maxLat) / 2; minLat = c - floorSpan / 2; maxLat = c + floorSpan / 2 }
        if maxLon - minLon < floorSpan * 1.6 { let c = (minLon + maxLon) / 2; minLon = c - floorSpan * 0.8; maxLon = c + floorSpan * 0.8 }
        let insetX = size.width * 0.18, insetY = size.height * 0.22
        let usableW = size.width - 2 * insetX, usableH = size.height - 2 * insetY
        var out: [String: CGPoint] = [:]
        for pin in pins {
            let fx = (pin.longitude - minLon) / (maxLon - minLon)
            let fy = 1 - (pin.latitude - minLat) / (maxLat - minLat)
            out[pin.id] = CGPoint(x: insetX + usableW * fx, y: insetY + usableH * fy)
        }
        return out
    }

    private func pinView(_ beer: BeerLog) -> some View {
        VStack(spacing: 4) {
            Circle()
                .fill(Theme.cream)
                .frame(width: 48, height: 48)
                .overlay {
                    DrinkGlassArt(drink: beer.served, level: beer.fillLevel(now: now), size: 34)
                }
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            Text("\(beer.ownerName) · \(HomeView.relativeLabel(beer.createdAt, now: now))")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.pinInk)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Theme.pinLabel, in: Capsule())
        }
    }
}

/// The sketched streets of the mockup: wide light green lines across a dark
/// green ground, a few long diagonals one way, a few crossing the other, a
/// couple of short connectors and one block that is a square. Drawn once,
/// deterministic, with a small hand wobble.
struct SketchStreets: View {
    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let street = Theme.mapStreet
            var rnd = SeededRandom(seed: 7)
            func wobbly(_ a: CGPoint, _ b: CGPoint) -> Path {
                var p = Path(); p.move(to: a)
                let n = 8
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n)
                    let x = a.x + (b.x - a.x) * t + CGFloat(rnd.next() - 0.5) * 3
                    let y = a.y + (b.y - a.y) * t + CGFloat(rnd.next() - 0.5) * 3
                    p.addLine(to: CGPoint(x: x, y: y))
                }
                return p
            }
            let wide = StrokeStyle(lineWidth: max(7, w * 0.02), lineCap: .round, lineJoin: .round)
            let thin = StrokeStyle(lineWidth: max(4, w * 0.011), lineCap: .round, lineJoin: .round)
            // Long streets, leaning one way.
            for k in 0..<4 {
                let x0 = w * (-0.15 + 0.38 * CGFloat(k)), x1 = x0 + w * 0.42
                context.stroke(wobbly(CGPoint(x: x0, y: -10), CGPoint(x: x1, y: h + 10)), with: .color(street), style: k == 1 ? thin : wide)
            }
            // Cross streets, leaning the other way.
            for k in 0..<4 {
                let y0 = h * (0.05 + 0.3 * CGFloat(k)), y1 = y0 - h * 0.35
                context.stroke(wobbly(CGPoint(x: -10, y: y0), CGPoint(x: w + 10, y: y1)), with: .color(street), style: k == 2 ? thin : wide)
            }
            // A couple of short connectors.
            context.stroke(wobbly(CGPoint(x: w * 0.30, y: h * 0.55), CGPoint(x: w * 0.52, y: h * 0.78)), with: .color(street), style: thin)
            context.stroke(wobbly(CGPoint(x: w * 0.62, y: h * 0.18), CGPoint(x: w * 0.80, y: h * 0.40)), with: .color(street), style: thin)
            // One block that is a square: a park or a square to stand on.
            let block = CGRect(x: w * 0.38, y: h * 0.40, width: w * 0.22, height: h * 0.26)
            context.fill(Path(roundedRect: block, cornerRadius: 10), with: .color(Theme.mapBlock))
        }
        .accessibilityHidden(true)
    }
}

/// A tiny deterministic generator, so the streets are the same on every launch.
struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double((state >> 11) & 0xFFFFFFFF) / Double(0xFFFFFFFF)
    }
}

extension Notification.Name {
    /// Posted by Home's map card; MainTabView brings the Map tab forward.
    static let pubDatesSwitchToMap = Notification.Name("pubDatesSwitchToMap")
}
