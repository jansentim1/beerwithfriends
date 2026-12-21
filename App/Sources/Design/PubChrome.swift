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
            Text("PUBDATES")
                .font(.system(size: 19, weight: .heavy, design: .rounded))
                .tracking(0.5)
                .foregroundStyle(Theme.label)
            Circle()
                .fill(Theme.cream)
                .frame(width: 28, height: 28)
                .overlay {
                    DrinkGlassArt(drink: DrinkCatalog.default, level: 0.8, size: 20)
                }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.chrome.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Theme.mint, lineWidth: 2)
        )
        .rotationEffect(.degrees(-2))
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
    case beers, friends, map, groups

    var label: String {
        switch self {
        case .beers: return "Beers"
        case .friends: return "Mates"
        case .map: return "Map"
        case .groups: return "Groups"
        }
    }
    var symbol: String {
        switch self {
        case .beers: return "mug"
        case .friends: return "person.2"
        case .map: return "map"
        case .groups: return "trophy"
        }
    }
    var identifier: String {
        switch self {
        case .beers: return "tab.beers"
        case .friends: return "tab.mates"
        case .map: return "tab.map"
        case .groups: return "tab.groups"
        }
    }
}

/// The floating four-tab bar of the mockup: a dark green slab with rounded
/// ends, the current tab on a darker rounded square.
struct PubTabBar: View {
    @Binding var selected: PubTab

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
                        Text(tab.label)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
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
                .accessibilityLabel(tab.label)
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

/// The map under the hero: where the mates are drinking right now, each pin
/// the glass they hold on a cream dot with their name and how long ago. The
/// whole card is a button to the Map tab.
struct HomeMapCard: View {
    let beers: [BeerLog]
    let myUid: String
    let now: Date
    let height: CGFloat

    @State private var position: MapCameraPosition = .automatic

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
        return ZStack {
            Map(position: $position, interactionModes: []) {
                ForEach(pins) { pin in
                    Annotation("", coordinate: pin.coordinate, anchor: .center) {
                        pinView(pin.beer)
                    }
                }
            }
            .mapStyle(.standard(elevation: .flat, pointsOfInterest: .excludingAll, showsTraffic: false))
            // The dark map tinted to the green of the mockup.
            .colorMultiply(Theme.mapTint)
            .onAppear { frame(pins) }
            .onChange(of: pins.map(\.id)) { _, _ in frame(pins) }

            if pins.isEmpty {
                Text("Mates with their place on show land here")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.labelSecondary)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 32)
                    .background(Theme.pill, in: Capsule())
            }
        }
        .frame(height: height)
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

    private func pinView(_ beer: BeerLog) -> some View {
        VStack(spacing: 4) {
            Circle()
                .fill(Theme.cream)
                .frame(width: 48, height: 48)
                .overlay {
                    DrinkGlassArt(drink: beer.served, level: beer.fillLevel(now: now), size: 34)
                }
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
            Text("\(beer.ownerUid == myUid ? "You" : beer.ownerName) · \(HomeView.relativeLabel(beer.createdAt, now: now))")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.pinInk)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(height: 22)
                .background(Theme.pinLabel, in: Capsule())
        }
    }

    private func frame(_ pins: [Pin]) {
        guard !pins.isEmpty else {
            position = .region(MKCoordinateRegion(
                center: CLLocationCoordinate2D(latitude: 52.37, longitude: 4.90),
                span: MKCoordinateSpan(latitudeDelta: 0.06, longitudeDelta: 0.06)))
            return
        }
        let lats = pins.map(\.coordinate.latitude), lons = pins.map(\.coordinate.longitude)
        let minLat = lats.min()!, maxLat = lats.max()!, minLon = lons.min()!, maxLon = lons.max()!
        let span = MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.9, 0.02),
                                    longitudeDelta: max((maxLon - minLon) * 1.9, 0.02))
        position = .region(MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2, longitude: (minLon + maxLon) / 2),
            span: span))
    }
}

extension Notification.Name {
    /// Posted by Home's map card; MainTabView brings the Map tab forward.
    static let pubDatesSwitchToMap = Notification.Name("pubDatesSwitchToMap")
}
