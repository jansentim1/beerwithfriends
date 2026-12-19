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

    var body: some View {
        NavigationStack {
            List {
                ForEach(DrinkFamily.allCases, id: \.self) { family in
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
            onPick(drink)
        } label: {
            HStack(spacing: 12) {
                // The feed row's glass: same size, same amber disc, empty.
                DrinkGlassView(drink: drink, level: 0, size: 44)
                    .frame(width: 56, height: 56)
                    .background(Theme.accentSoft, in: Circle())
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(drink.label)
        .accessibilityHint("Pours the glass, then opens the camera")
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("home.drink.\(drink.id)")
    }
}

#Preview {
    Text("Home")
        .sheet(isPresented: .constant(true)) {
            AllDrinksSheet(current: DrinkCatalog.default) { _ in }
        }
}
