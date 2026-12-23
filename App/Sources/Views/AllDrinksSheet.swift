import BeerKit
import SwiftUI

// COMPILE-PARKED (1.0.6): no Xcode on this machine. Written against iOS 17 SDK
// APIs; the `ios-build` workflow is the first compiler to see it.

/// Every drink in one list, a section per family. The hero on Home shows one
/// glass at a time; this is the way to see them all at once, the VoiceOver
/// path through the catalogue, and the fallback if a swipe is the wrong tool
/// (plan 2026-12-19, Release 2). A tap picks the drink and the caller closes the
/// sheet, so from here it is the same pour and camera as a tap on the disc.
struct AllDrinksSheet: View {
    /// The drink last picked, marked with a checkmark.
    let current: Drink?
    let onPick: (Drink) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The row just tapped: its glass pours for a beat before the sheet goes,
    /// so the pick reads as a pour here too. Also stops a second tap.
    @State private var pouring: Drink?

    var body: some View {
        NavigationStack {
            List {
                ForEach(DrinkFamily.pickable, id: \.self) { family in
                    Section(family.label) {
                        ForEach(DrinkCatalog.drinks(in: family)) { drink in
                            row(drink)
                        }
                    }
                }
            }
            .navigationTitle("All drinks")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier("home.allDrinks.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func row(_ drink: Drink) -> some View {
        let isCurrent = drink == current
        // No haptic here: the pick lands as a pour on Home, which plays its own.
        return Button {
            pick(drink)
        } label: {
            HStack(spacing: 12) {
                // The bare glass: in a list of thirty the amber wash on every
                // row was noise. The 56 pt frame keeps the labels aligned
                // whatever the glass's width.
                DrinkGlassArt(drink: drink, level: drink == pouring ? 1 : 0, size: 44)
                    .frame(width: 56, height: 56)
                Text(drink.label)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if isCurrent {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.accentInk)
                }
            }
            // The whole row is the button: the insets live inside the label,
            // so the gutters are not dead.
            .padding(.horizontal, 16)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets())
        .accessibilityLabel(drink.label)
        .accessibilityHint("Pours the glass, then opens the camera")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("home.drink.\(drink.id)")
    }

    /// Pour for half a second, then hand the drink over; the caller closes
    /// the sheet. Here the rendered glass walks its level frames rather than
    /// running the hero's reveal: at 44 pt in a row the difference does not
    /// show, and the row has no room for the foam band.
    private func pick(_ drink: Drink) {
        guard pouring == nil else { return }
        // Sound first, before anything waits.
        PourSound.play(drink.family)
        withAnimation(reduceMotion ? Theme.quick : .timingCurve(0.2, 0.9, 0.3, 1.0, duration: 0.5)) {
            pouring = drink
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(reduceMotion ? 200 : 500))
            onPick(drink)
        }
    }
}

#Preview {
    Text("Home")
        .sheet(isPresented: .constant(true)) {
            AllDrinksSheet(current: DrinkCatalog.default) { _ in }
        }
}
