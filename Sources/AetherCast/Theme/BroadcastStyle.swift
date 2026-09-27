import SwiftUI

public struct StudioCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 4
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
    var cornerRadius: CGFloat = 4
    var lineWidth: CGFloat = 2.0
    
    public func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        tally == .program ? BroadcastColors.programRed :
                        tally == .preview ? BroadcastColors.previewGreen :
                        tally == .overlay ? BroadcastColors.overlayAmber :
                        Color.clear,
                        lineWidth: tally == .off ? 0 : lineWidth
                    )
            )
    }
}

public extension View {
    func studioCard(cornerRadius: CGFloat = 4, borderColor: Color = BroadcastColors.borderSubtle) -> some View {
        self.modifier(StudioCardModifier(cornerRadius: cornerRadius, borderColor: borderColor))
    }
    
    func tallyBorder(tally: TallyState, cornerRadius: CGFloat = 4) -> some View {
        self.modifier(TallyBorderModifier(tally: tally, cornerRadius: cornerRadius))
    }
}

// Professional Broadcast Button Style
public struct BroadcastActionButtonStyle: ButtonStyle {
    public var accentColor: Color = BroadcastColors.neutralAccent
    public var isActive: Bool = false
    public var isDanger: Bool = false
    
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 3)
                    .fill(
                        isActive ? accentColor :
                        isDanger ? BroadcastColors.programRed.opacity(0.8) :
                        configuration.isPressed ? BroadcastColors.cardHover :
                        BroadcastColors.cardBg
                    )
            )
            .foregroundColor(isActive ? .black : (isDanger ? .white : BroadcastColors.textPrimary))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .stroke(
                        isActive ? accentColor :
                        isDanger ? BroadcastColors.programRed :
                        BroadcastColors.borderMedium,
                        lineWidth: 1
                    )
            )
    }
}
