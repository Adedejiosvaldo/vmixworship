import SwiftUI

public struct StudioCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 8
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
    var cornerRadius: CGFloat = 8
    var lineWidth: CGFloat = 2.5
    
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
            .shadow(
                color: tally == .program ? BroadcastColors.programRed.opacity(0.35) :
                       tally == .preview ? BroadcastColors.previewGreen.opacity(0.35) :
                       tally == .overlay ? BroadcastColors.overlayAmber.opacity(0.35) :
                       Color.clear,
                radius: 6, x: 0, y: 0
            )
    }
}

public extension View {
    func studioCard(cornerRadius: CGFloat = 8, borderColor: Color = BroadcastColors.borderSubtle) -> some View {
        self.modifier(StudioCardModifier(cornerRadius: cornerRadius, borderColor: borderColor))
    }
    
    func tallyBorder(tally: TallyState, cornerRadius: CGFloat = 8) -> some View {
        self.modifier(TallyBorderModifier(tally: tally, cornerRadius: cornerRadius))
    }
}

// Professional Broadcast Button Styles
public struct BroadcastActionButtonStyle: ButtonStyle {
    public var accentColor: Color
    public var isActive: Bool = false
    public var isDanger: Bool = false
    
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .fill(
                        isActive ? accentColor :
                        isDanger ? BroadcastColors.programRed.opacity(0.2) :
                        configuration.isPressed ? BroadcastColors.cardHover :
                        BroadcastColors.cardBg
                    )
            )
            .foregroundColor(isActive ? .black : BroadcastColors.textPrimary)
            .overlay(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(isActive ? accentColor : BroadcastColors.borderMedium, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.easeInOut(duration: 0.12), value: configuration.isPressed)
    }
}
