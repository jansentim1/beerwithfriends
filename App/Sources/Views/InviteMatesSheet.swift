import BeerKit
import SwiftUI

// COMPILE-PARKED (1.0.9): no Xcode on this machine; the `ios-build` workflow
// is the first compiler to see it.

/// The step after the username (1.0.9). With 24 downloads and one group, the
/// app grew only when someone sent a link by hand (Tim, 2026-12-25: "hoe gaan
/// we dit promoten? en meer users krijgen"). So the first thing a new account
/// sees is the invite, not an empty feed: your link, ready to send, and the
/// way to a group for the crew. Shown once, right after `claimUsername`;
/// a username change does not bring it back.
struct InviteMatesSheet: View {
    let profile: UserProfile
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var link: URL { URL(string: MateLink.link(for: profile.username))! }

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { proxy in
                ScrollView {
                    VStack(spacing: 20) {
                        Spacer(minLength: 0)
                            .frame(maxHeight: proxy.size.height * 0.06)
                        glasses
                        VStack(spacing: 10) {
                            Text("Now get your mates in")
                                .font(Theme.displayLarge)
                                .foregroundStyle(Theme.label)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityAddTraits(.isHeader)
                            Text("PubDates is quiet on your own. Send your link: it opens the app and adds you as a mate, or gets them the app first.")
                                .font(.body)
                                .foregroundStyle(Theme.labelSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text(MateLink.link(for: profile.username).replacingOccurrences(of: "https://", with: ""))
                            .font(.footnote.weight(.semibold).monospaced())
                            .foregroundStyle(Theme.accentInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 32)
                            .background(Theme.pill, in: Capsule())
                            .accessibilityLabel("Your link, \(MateLink.link(for: profile.username))")
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 24)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
            footer
        }
        .background(Theme.ground.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    /// Two full glasses on the coaster: you and a mate, the picture of the app.
    private var glasses: some View {
        ZStack {
            CoasterBackground(diameter: 220)
                .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
            HStack(alignment: .bottom, spacing: -6) {
                DrinkGlassArt(drink: DrinkCatalog.drink(id: "pils") ?? DrinkCatalog.default, level: 1, size: 112)
                DrinkGlassArt(drink: DrinkCatalog.drink(id: "red") ?? DrinkCatalog.default, level: 1, size: 112)
            }
            .offset(y: -6)
        }
        .accessibilityHidden(true)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            ShareLink(item: link,
                      subject: Text("Add me on PubDates"),
                      message: Text("Add me on PubDates. Tap the link and it opens the app and adds me, or gets you the app first.")) {
                Label("Invite mates", systemImage: "square.and.arrow.up")
                    .labelStyle(.titleAndIcon)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(HeroButtonStyle())
            .accessibilityLabel("Invite mates")
            .accessibilityHint("Opens the share sheet with your link")
            .accessibilityIdentifier("invite.share")

            Button {
                Haptics.light()
                dismiss()
                // The Groups tab's empty state carries "Create a group".
                NotificationCenter.default.post(name: .pubDatesSwitchToGroups, object: nil)
            } label: {
                Text("Make a group for the crew")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PillButtonStyle(emphasis: .tinted))
            .accessibilityIdentifier("invite.group")

            Button("Later") { dismiss() }
                .font(.subheadline)
                .tint(Theme.labelSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .accessibilityIdentifier("invite.later")
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }
}
