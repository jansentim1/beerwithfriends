import BeerKit
import MapKit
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

/// The map under the hero: a real Apple map again since 2026-12-23 (Tim: "doe
/// de echte kaart op home"; the sketched streets of the mockup read as a
/// picture with made-up streets, and its decorative block looked like a UI
/// element to Gijs). The dark standard map, muted and without points of
/// interest, under a translucent green wash so it sits in the chrome; the
/// mates' pins and your own yellow dot are drawn ABOVE the wash by converting
/// their coordinates with a `MapReader`, so the cream discs stay cream. No
/// interaction: a tap opens the Map tab.
struct HomeMapCard: View {
    let beers: [BeerLog]
    let myUid: String
    let now: Date
    /// Drinks whose view-once photo you can still open: their pins get the
    /// amber ring and the card's corner counts them, as a door to the Feed
    /// (Tim, 2026-12-23, after the mates strip went: "you do need to click to
    /// the feed from home or map, or get those alert numbers on feed").
    var sealedIds: Set<String> = []

    @State private var position: MapCameraPosition = .automatic
    /// Bumped as the camera settles, so the converted pin positions follow it.
    @State private var cameraTick = 0

    private struct Pin: Identifiable {
        let id: String
        let beer: BeerLog
        let coordinate: CLLocationCoordinate2D
    }

    private var pins: [Pin] {
        beers.compactMap { beer in
            guard let c = beer.placeCoordinate else { return nil }
            return Pin(id: beer.id, beer: beer, coordinate: CLLocationCoordinate2D(latitude: c.latitude, longitude: c.longitude))
        }
    }

    var body: some View {
        let pins = self.pins
        return MapReader { proxy in
            ZStack {
                Map(position: $position, interactionModes: [])
                    .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll, showsTraffic: false))
                    .mapControlVisibility(.hidden)
                    .overlay(Theme.mapGround.opacity(0.45).allowsHitTesting(false))
                    .onAppear { frame(pins) }
                    .onChange(of: pins.map(\.id)) { _, _ in frame(pins) }
                    // `.onEnd`, not `.continuous`: one re-render when the camera settles
                    // rather than sixty a second while it moves.
                    .onMapCameraChange(frequency: .onEnd) { _ in cameraTick &+= 1 }

                // Pins above the wash. `cameraTick` is read so the positions are
                // recomputed as the camera moves into place.
                let _ = cameraTick
                if let mine = pins.first(where: { $0.beer.ownerUid == myUid }),
                   let me = proxy.convert(mine.coordinate, to: .local) {
                    Circle()
                        .fill(Theme.accent.opacity(0.28))
                        .frame(width: 44, height: 44)
                        .position(me)
                    Circle()
                        .fill(Theme.accent)
                        .frame(width: 18, height: 18)
                        .overlay(Circle().strokeBorder(Theme.paper, lineWidth: 3))
                        .position(me)
                }
                // Sealed pins above the others: in the rig joost's ringed pin hid
                // behind menno's at the same bar.
                ForEach(pins.sorted { sealedIds.contains($0.id) && !sealedIds.contains($1.id) ? false : true }) { pin in
                    if pin.beer.ownerUid != myUid, let point = proxy.convert(pin.coordinate, to: .local) {
                        pinView(pin.beer)
                            .position(x: point.x, y: point.y + 18)
                            .zIndex(sealedIds.contains(pin.id) ? 1 : 0)
                    }
                }
                if pins.isEmpty {
                    Text("Mates with their place on show land here")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Theme.labelSecondary)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 32)
                        .background(Theme.pill, in: Capsule())
                }
            }
        }
        // The parent sizes it: on the Beers tab, everything under the strip.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        .overlay(alignment: .topLeading) {
            if !sealedIds.isEmpty {
                Button {
                    Haptics.light()
                    NotificationCenter.default.post(name: .pubDatesSwitchToFeed, object: nil)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text("\(sealedIds.count) \(sealedIds.count == 1 ? "photo" : "photos") to view")
                            .font(.system(size: 13, weight: .bold, design: .rounded))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 12)
                    .frame(height: 32)
                    .background(Theme.accent, in: Capsule())
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                }
                .buttonStyle(.plain)
                .padding(16)
                .accessibilityLabel("\(sealedIds.count) photos to view")
                .accessibilityHint("Opens the Feed")
                .accessibilityIdentifier("home.toView")
            }
        }
    }

    private func pinView(_ beer: BeerLog) -> some View {
        VStack(spacing: 4) {
            Circle()
                .fill(Theme.cream)
                .frame(width: 48, height: 48)
                .overlay {
                    DrinkGlassArt(drink: beer.served, level: beer.fillLevel(now: now), size: 34)
                }
                // The amber ring of the sealed photo chip: this mate has a photo for you.
                .overlay(Circle().strokeBorder(sealedIds.contains(beer.id) ? Theme.accent : .clear, lineWidth: 3))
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

    /// The pins' bounding box with room around it, never zoomed in past a
    /// street or two; Amsterdam when nobody has a place on show.
    private func frame(_ pins: [Pin]) {
        guard !pins.isEmpty else {
            position = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 52.37, longitude: 4.90),
                span: MKCoordinateSpan(latitudeDelta: 0.06, longitudeDelta: 0.06)))
            return
        }
        let lats = pins.map(\.coordinate.latitude), lons = pins.map(\.coordinate.longitude)
        let minLat = lats.min()!, maxLat = lats.max()!, minLon = lons.min()!, maxLon = lons.max()!
        let span = MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 2.2, 0.012),
                                    longitudeDelta: max((maxLon - minLon) * 2.2, 0.02))
        // Centre south of the pins: the floating tab bar covers the bottom
        // ~100 pt of the card and a pin hangs 70 pt under its coordinate (disc
        // and label), so the pins belong in the card's upper part. At 0.18 the
        // lowest label still touched the bar on the iPhone 16e rig.
        position = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2 - span.latitudeDelta * 0.26,
                                           longitude: (minLon + maxLon) / 2),
            span: span))
    }
}

extension Notification.Name {
    /// Posted by Home's map card; MainTabView brings the Map tab forward.
    static let pubDatesSwitchToMap = Notification.Name("pubDatesSwitchToMap")
}
