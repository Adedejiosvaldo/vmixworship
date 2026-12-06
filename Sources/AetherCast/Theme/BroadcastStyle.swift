import SwiftUI

public struct StudioCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 6
    var borderColor: Color = BroadcastColors.borderSubtle
    var borderWidth: CGFloat = 1

    public func body(content: Content) -> some View {
        content
            .background(BroadcastColors.panelBg)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(borderColor, lineWidth: borderWidth)
            )
    }
}

public struct TallyBorderModifier: ViewModifier {
    var tally: TallyState
    var cornerRadius: CGFloat = 6
    var lineWidth: CGFloat = 1.0

    public func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        tally == .program ? BroadcastColors.programRed.opacity(0.75) :
                        tally == .preview ? BroadcastColors.previewGreen.opacity(0.65) :
                        tally == .overlay ? BroadcastColors.overlayAmber.opacity(0.65) :
                        BroadcastColors.borderSubtle,
                        lineWidth: tally == .off ? 1 : lineWidth
                    )
            )
    }
}

public extension View {
    func studioCard(cornerRadius: CGFloat = 6, borderColor: Color = BroadcastColors.borderSubtle) -> some View {
        self.modifier(StudioCardModifier(cornerRadius: cornerRadius, borderColor: borderColor))
    }

    func tallyBorder(tally: TallyState, cornerRadius: CGFloat = 6) -> some View {
        self.modifier(TallyBorderModifier(tally: tally, cornerRadius: cornerRadius))
    }
}

// Restrained Monochrome Action Button Style
public struct BroadcastActionButtonStyle: ButtonStyle {
    public var accentColor: Color = BroadcastColors.neutralAccent
    public var isActive: Bool = false
    public var isDanger: Bool = false

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .medium))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(
                        isDanger ? BroadcastColors.programRed.opacity(0.18) :
                        isActive ? BroadcastColors.cardHover :
                        configuration.isPressed ? BroadcastColors.cardHover :
                        BroadcastColors.surfaceBg
                    )
            )
            .foregroundColor(
                isDanger ? BroadcastColors.programRed :
                isActive ? BroadcastColors.textPrimary :
                BroadcastColors.textSecondary
            )
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(
                        isDanger ? BroadcastColors.programRed.opacity(0.55) :
                        isActive ? BroadcastColors.borderBright :
                        BroadcastColors.borderMedium,
                        lineWidth: 1
                    )
            )
    }
}

/// The app's normal push button. Use this instead of `.bordered`: in the active window
/// macOS draws that style's text in the app's tint, a dark grey that can't be read.
struct ThemedButtonStyle: ButtonStyle {
    enum Kind { case normal, selected, live }
    var kind: Kind = .normal

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, kind: kind)
    }

    private struct Face: View {
        let configuration: Configuration
        let kind: Kind
        @Environment(\.isEnabled) private var isEnabled
        @Environment(\.controlSize) private var controlSize
        @State private var isHovered = false

        private var height: CGFloat {
            switch controlSize {
            case .mini, .small: return 24
            case .regular: return 28
            default: return 32
            }
        }

        private var fill: Color {
            switch kind {
            case .live: return Console.red
            case .selected: return BroadcastColors.brass
            case .normal: return isHovered && isEnabled ? BroadcastColors.cardHover : BroadcastColors.cardBg
            }
        }

        private var text: Color {
            switch kind {
            case .live: return .white
            case .selected: return Console.legend(on: BroadcastColors.brass)
            case .normal: return BroadcastColors.textPrimary
            }
        }

        var body: some View {
            configuration.label
                .font(.system(size: controlSize == .small ? 12 : 13, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(text)
                .padding(.horizontal, controlSize == .small ? 10 : 13)
                .frame(height: height) // fixed: a minimum would stretch whatever is beside it
                .background(Capsule().fill(fill))
                .overlay(Capsule().fill(Color.black.opacity(configuration.isPressed ? 0.2 : 0)).allowsHitTesting(false))
                .opacity(isEnabled ? 1 : 0.5)
                .contentShape(Capsule())
                .onHover { isHovered = $0 }
        }
    }
}

extension ButtonStyle where Self == ThemedButtonStyle {
    static var themed: ThemedButtonStyle { ThemedButtonStyle() }
    static func themed(_ kind: ThemedButtonStyle.Kind) -> ThemedButtonStyle { ThemedButtonStyle(kind: kind) }
}
