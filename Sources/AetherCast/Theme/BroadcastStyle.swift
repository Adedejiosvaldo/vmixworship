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
