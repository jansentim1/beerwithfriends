import BeerKit
import SwiftUI
import UIKit

// COMPILE-PARKED (1.0.9): no Xcode on this machine; the `ios-build` workflow
// is the first compiler to see it.

// The share card (1.0.9): a drink as a 1080 x 1920 picture for an Instagram
// story or a WhatsApp group, with the link on it. Every post is an ad in front
// of exactly the people the app is for (Tim, 2026-12-25: "hoe gaan we dit
// promoten?"). It is the coaster and the full glass from the Beers tab, the
// name line a mate's push carries, and the mate link, on Gijs's green.
// Fixed point sizes throughout: this is an image, not a screen, so Dynamic
// Type has no say in it.

// MARK: - The card

/// 360 x 640 pt, rendered at 3x by `ShareCardRenderer`.
struct DrinkShareCard: View {
    let beer: BeerLog
    let profile: UserProfile

    static let size = CGSize(width: 360, height: 640)

    private var drink: Drink { beer.served }

    var body: some View {
        ZStack {
            Theme.ground
            VStack(spacing: 0) {
                PubBadge()
                    .padding(.top, 44)
                Spacer(minLength: 0)
                ZStack {
                    CoasterBackground(diameter: 300)
                        .shadow(color: .black.opacity(0.28), radius: 18, y: 10)
                    DrinkGlassArt(drink: drink, level: 1, size: 190)
                        .offset(y: -8)
                }
                Spacer(minLength: 0)
                VStack(spacing: 10) {
                    Text("\(profile.displayName) is having \(drink.pushPhrase)")
                        .font(.system(size: 30, weight: .heavy, design: .rounded))
                        .foregroundStyle(Theme.label)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .minimumScaleFactor(0.7)
                    Text(metaLine)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(Theme.labelSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 28)
                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    Text("Tap when you're having one")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.label)
                    Text(MateLink.link(for: profile.username).replacingOccurrences(of: "https://", with: ""))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 16)
                        .frame(height: 36)
                        .background(Theme.accent, in: Capsule())
                }
                .padding(.bottom, 44)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    /// "📍 Café De Zon · 21:14" or just the time.
    private var metaLine: String {
        let time = beer.createdAt.formatted(date: .omitted, time: .shortened)
        if let place = beer.place, !place.isEmpty { return "📍 \(place) · \(time)" }
        return time
    }
}

// MARK: - Rendering

enum ShareCardRenderer {
    /// The card as a 1080 x 1920 image. Main actor: the glass frames are
    /// looked up through `DrinkGlassImageView.available`, which is.
    @MainActor
    static func render(beer: BeerLog, profile: UserProfile) -> UIImage? {
        let renderer = ImageRenderer(content: DrinkShareCard(beer: beer, profile: profile))
        renderer.scale = 3
        renderer.proposedSize = ProposedViewSize(DrinkShareCard.size)
        return renderer.uiImage
    }
}

// MARK: - The sheet

/// What a tap on Share on your own row opens: the card as it will go out,
/// and the share sheet under one button. Rendering takes a beat on an older
/// phone, so the preview has a spinner.
struct ShareCardSheet: View {
    let beer: BeerLog
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Group {
                    if let image {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
                            .accessibilityLabel("Your share card: \(profile.displayName) is having \(beer.served.pushPhrase)")
                            .accessibilityIdentifier("share.preview")
                    } else {
                        ProgressView()
                            .tint(Theme.label)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 48)
                .padding(.top, 8)

                Text("Story size. Put it on Instagram or in the group chat; the link gets them the app.")
                    .font(.footnote)
                    .foregroundStyle(Theme.labelSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 24)

                if let image {
                    ShareLink(item: Image(uiImage: image),
                              preview: SharePreview("\(profile.displayName) is having \(beer.served.pushPhrase)",
                                                    image: Image(uiImage: image))) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .labelStyle(.titleAndIcon)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(HeroButtonStyle())
                    .accessibilityIdentifier("share.send")
                    .padding(.horizontal, 20)
                    .padding(.bottom, 12)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("Share your \(beer.served.label.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("share.done")
                }
            }
            .task {
                // Off the first frame, so the sheet is up before the render runs.
                await Task.yield()
                image = ShareCardRenderer.render(beer: beer, profile: profile)
            }
        }
        .preferredColorScheme(.dark)
    }
}
