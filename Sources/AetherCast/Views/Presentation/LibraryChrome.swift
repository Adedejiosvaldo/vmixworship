import SwiftUI

// Shared building blocks for the library tabs (Bible, Songs, Media, Flyers),
// so every tab has the same grammar: scope chip + one big field on top,
// serif content in the middle, a footer that names the selection and its actions.

/// Brass chip for "which collection am I searching" (KJV, Library, Online…).
struct ScopeChip<Content: View>: View {
    let title: String
    @ViewBuilder let menu: () -> Content

    var body: some View {
        Menu(content: menu) {
            Text(title)
                .font(AetherType.ui(12, .semibold))
                .foregroundColor(BroadcastColors.brass)
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .padding(.horizontal, 8)
        .frame(height: 32)
        .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.brassSoft))
    }
}

/// The one large serif field each tab is driven from.
struct LibraryField: View {
    let placeholder: String
    @Binding var text: String
    var isFocused: Bool = false
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(AetherType.content(16, .semibold))
                .foregroundColor(BroadcastColors.textPrimary)
                .onSubmit(onSubmit)
            if !text.isEmpty {
                Button(action: { text = "" }) {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textMuted)
                }
                .buttonStyle(.plain)
                .help("Clear")
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 6).fill(BroadcastColors.canvasBg))
        .overlay(RoundedRectangle(cornerRadius: 6)
            .stroke(isFocused ? BroadcastColors.brass.opacity(0.6) : BroadcastColors.borderSubtle, lineWidth: 1))
    }
}

/// Top area of a library tab.
struct LibraryHeader<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(BroadcastColors.panelBg)
    }
}

/// Bottom bar of a library tab: what's selected (serif), then actions.
struct LibraryFooter<Actions: View>: View {
    let label: String
    var isEmpty: Bool = false
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(BroadcastColors.borderSubtle).frame(height: 1)
            HStack(spacing: 12) {
                Text(label)
                    .font(AetherType.content(14, .semibold))
                    .foregroundColor(isEmpty ? BroadcastColors.textMuted : BroadcastColors.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                actions()
            }
            .padding(.horizontal, 16)
            .frame(height: 44)
            .background(BroadcastColors.panelBg)
        }
    }
}

/// Quiet footer action. `primary` gets the card fill.
struct FooterButton: View {
    let title: String
    var primary: Bool = true
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(AetherType.ui(12, .medium))
                .fixedSize()
                .foregroundColor(isEnabled ? (primary ? BroadcastColors.textPrimary : BroadcastColors.textSecondary) : BroadcastColors.textMuted)
                .padding(.horizontal, 10)
                .frame(height: 28)
                .background(RoundedRectangle(cornerRadius: 6).fill(primary ? BroadcastColors.cardBg : Color.clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.broadcastPress)
    }
}

/// Text tabs with a brass underline — the same treatment as Bible/Songs/Media/Flyers.
struct TextTabs<Tab: Hashable>: View {
    let tabs: [Tab]
    @Binding var selection: Tab
    let label: (Tab) -> String

    var body: some View {
        HStack(spacing: 16) {
            ForEach(tabs, id: \.self) { tab in
                let isSelected = selection == tab
                Button(action: { selection = tab }) {
                    Text(label(tab))
                        .font(AetherType.ui(12, isSelected ? .semibold : .regular))
                        .foregroundColor(isSelected ? BroadcastColors.textPrimary : BroadcastColors.textMuted)
                        .frame(height: 26)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(isSelected ? BroadcastColors.brass : .clear).frame(height: 2)
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Centered message for empty or error states, with an optional action.
struct LibraryEmptyState: View {
    let title: String
    let detail: String
    var actionTitle: String? = nil
    var action: () -> Void = {}

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(AetherType.content(16, .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            Text(detail)
                .font(AetherType.ui(12))
                .foregroundColor(BroadcastColors.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if let actionTitle {
                FooterButton(title: actionTitle, action: action)
                    .padding(.top, 4)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
