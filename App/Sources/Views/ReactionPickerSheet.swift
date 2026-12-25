import BeerKit
import SwiftUI

/// Sending a reaction back on a mate's drink: six presets, any other emoji, or a
/// few words of your own (Tim, 2026-09-18: "emojis for custom should be free but
/// text then custom"). One per mate per drink; since 2026-12-25 it can be
/// switched (Tim: "ik kan niet wisselen als ik heb gereageerd, dat moet
/// kunnen"), so the tile you chose is marked and any other tile replaces it.
/// Cheers stays a one-off. Closes as soon as something is sent.
struct ReactionPickerSheet: View {
    let ownerName: String
    /// True once you have cheersed this drink: the 🍻 tile goes quiet rather
    /// than disappearing, so the row of options keeps its shape.
    let hasCheersed: Bool
    /// The reaction you already sent on this drink, if any: its tile is marked
    /// and quiet, the others switch to themselves.
    let currentReaction: String?
    /// Called with the raw text, or "🍻" for a cheers; the parent routes it.
    let onSend: (String) -> Void
    /// Opens the list of who already reacted.
    let onSeeWho: () -> Void

    /// Cheers first — it is the one everyone reaches for, and the pill that
    /// opens this sheet is the 🍻 pill (Tim, 2026-10-03: pressing it should
    /// open the options, not just send a like).
    private var tiles: [String] { [Reaction.cheers] + Reaction.presets }

    @Environment(\.dismiss) private var dismiss
    @State private var custom = ""
    @FocusState private var fieldFocused: Bool

    private var trimmed: String? { Reaction.normalize(custom) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Say something back")
                            .font(Theme.displayTitle2)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityAddTraits(.isHeader)
                        if let currentReaction {
                            Text("You reacted \(currentReaction). Tap another to switch.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("reaction.current")
                        }
                    }

                    // The quick way: one tap, sheet closes.
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3),
                              spacing: 10) {
                        ForEach(tiles, id: \.self) { emoji in
                            let isCheers = emoji == Reaction.cheers
                            // Cheers is spent once given; a reaction tile is
                            // spent only when it is the one you already sent.
                            let spent = isCheers ? hasCheersed : currentReaction == emoji
                            let isMine = !isCheers && currentReaction == emoji
                            Button {
                                send(emoji)
                            } label: {
                                Text(emoji)
                                    .font(.system(size: 30))
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 60)
                                    .background(
                                        isMine ? AnyShapeStyle(Theme.accent)
                                            : spent ? AnyShapeStyle(Color(.tertiarySystemFill))
                                            : AnyShapeStyle(Theme.accentSoft),
                                        in: RoundedRectangle(cornerRadius: Theme.cardRadius,
                                                             style: .continuous))
                                    .opacity(spent && !isMine ? 0.5 : 1)
                            }
                            .buttonStyle(.plain)
                            .disabled(spent)
                            .accessibilityLabel(isMine ? "Your reaction, \(emoji)"
                                                : spent ? "Already cheersed"
                                                : currentReaction == nil ? "React with \(emoji)"
                                                : "Switch to \(emoji)")
                            .accessibilityIdentifier("reaction.preset.\(emoji)")
                        }
                    }

                    // The custom way: the emoji keyboard is one tap away in the
                    // same field, so "any emoji" and "a few words" are one control.
                    VStack(alignment: .leading, spacing: 10) {
                        TextField("Any emoji, or a few words", text: $custom)
                            .focused($fieldFocused)
                            .font(.body)
                            .submitLabel(.send)
                            .onSubmit { if let trimmed { send(trimmed) } }
                            .padding(.horizontal, 14)
                            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: Theme.cardRadius,
                                                         style: .continuous).fill(Theme.surface))
                            .accessibilityIdentifier("reaction.custom")
                            .accessibilityLabel("Custom reaction")
                        Text("Up to \(Reaction.maxLength) characters. \(ownerName) sees it on their drink.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 4)
                    }

                    let sendDisabled = trimmed == nil || trimmed == currentReaction
                    Button {
                        if let trimmed { send(trimmed) }
                    } label: {
                        Text("Send")
                    }
                    .buttonStyle(HeroButtonStyle())
                    .disabled(sendDisabled)
                    .opacity(sendDisabled ? 0.5 : 1)
                    .animation(Theme.quick, value: sendDisabled)
                    .accessibilityIdentifier("reaction.send")

                    Button {
                        Haptics.light()
                        // The names open from this sheet's `onDismiss`: two
                        // sibling sheets handing over while the first is still
                        // presented is the tap that does nothing.
                        onSeeWho()
                        dismiss()
                    } label: {
                        Text("See who reacted")
                    }
                    .buttonStyle(PillButtonStyle(emphasis: .quiet))
                    .frame(minHeight: 44)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("reaction.seeWho")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.ground.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }

    private func send(_ raw: String) {
        // The quiet controls are the signal; this is the belt that stops a stale
        // keyboard submit from buzzing success and sending nothing.
        let spent = raw == Reaction.cheers ? hasCheersed : raw == currentReaction
        guard !spent else { return }
        Haptics.light()
        onSend(raw)
        dismiss()
    }
}
