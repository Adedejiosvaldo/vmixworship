import SwiftUI

/// Design tokens for AetherCast — the "sanctuary" world: warm nave-dark surfaces,
/// hymnal-paper text, a brass accent for what is selected or cued, and red only
/// for what the room is actually seeing. Structure comes from warm tonal steps.
public enum BroadcastColors {
    // Warm nave-dark surface ladder (brown-black, never blue)
    public static let canvasBg = Color(red: 0.078, green: 0.067, blue: 0.059)        // #14110F
    public static let panelBg = Color(red: 0.102, green: 0.090, blue: 0.078)         // #1A1714
    public static let surfaceBg = Color(red: 0.129, green: 0.114, blue: 0.100)       // #211D19
    public static let cardBg = Color(red: 0.161, green: 0.141, blue: 0.122)          // #29241F
    public static let cardHover = Color(red: 0.200, green: 0.176, blue: 0.153)       // #332D27

    // Tally — red is reserved for "the room sees this"
    public static let programRed = Color(red: 0.85, green: 0.29, blue: 0.23)         // #D94A3B
    public static let previewGreen = Color(red: 0.49, green: 0.64, blue: 0.42)       // #7DA36B muted sage (switcher preview)
    public static let overlayAmber = Color(red: 0.84, green: 0.62, blue: 0.30)       // #D69E4D

    // Brass — selection, cued, focus
    public static let brass = Color(red: 0.79, green: 0.63, blue: 0.35)              // #C9A15A
    public static let brassSoft = Color(red: 0.79, green: 0.63, blue: 0.35).opacity(0.16)
    public static let accent = brass
    public static let neutralAccent = Color(red: 0.93, green: 0.90, blue: 0.85)
    /// Projector light — the warm glow reserved for the live slide.
    public static let projectorGlow = Color(red: 1.0, green: 0.86, blue: 0.62)

    // Primary action: paper on dark
    public static let primaryActionBg = Color(red: 0.93, green: 0.90, blue: 0.85)    // #EDE6DA
    public static let primaryActionFg = Color(red: 0.10, green: 0.09, blue: 0.08)

    // Hairlines (warm)
    public static let borderSubtle = Color(red: 1, green: 0.93, blue: 0.82).opacity(0.06)
    public static let borderMedium = Color(red: 1, green: 0.93, blue: 0.82).opacity(0.11)
    public static let borderBright = Color(red: 1, green: 0.93, blue: 0.82).opacity(0.20)

    // Hymnal-paper type ladder
    public static let textPrimary = Color(red: 0.93, green: 0.90, blue: 0.85)        // #EDE6DA
    public static let textSecondary = Color(red: 0.70, green: 0.66, blue: 0.60)      // #B3A899
    public static let textMuted = Color(red: 0.48, green: 0.44, blue: 0.39)          // #7A7064

    // Audio meters
    public static let vuGreen = Color(red: 0.49, green: 0.64, blue: 0.42)
    public static let vuYellow = Color(red: 0.84, green: 0.68, blue: 0.30)
    public static let vuRed = Color(red: 0.85, green: 0.29, blue: 0.23)

    // Compatibility tokens
    public static let chassisBezel = panelBg
    public static let chassisSpecular = Color.white.opacity(0.05)
    public static let tallyProgramGlow = programRed.opacity(0.25)
    public static let tallyPreviewGlow = previewGreen.opacity(0.25)
}

/// Type: SF Pro for controls; New York (Apple's serif) for content —
/// song titles, scripture, the order of service — so it reads like a bulletin.
public enum AetherType {
    public static func content(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }
    public static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Tactile Button Feedback

public struct BroadcastPressButtonStyle: ButtonStyle {
    public var scaleAmount: CGFloat
    public var duration: Double

    public init(scaleAmount: CGFloat = 0.97, duration: Double = 0.10) {
        self.scaleAmount = scaleAmount
        self.duration = duration
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.65 : 1.0)
    }
}

public extension ButtonStyle where Self == BroadcastPressButtonStyle {
    static var broadcastPress: BroadcastPressButtonStyle {
        BroadcastPressButtonStyle()
    }
    static func broadcastPress(scale: CGFloat = 0.97, duration: Double = 0.10) -> BroadcastPressButtonStyle {
        BroadcastPressButtonStyle(scaleAmount: scale, duration: duration)
    }
}

// MARK: - Minimalist Console Pushbutton

public struct BroadcastHardwareKeycap<Content: View>: View {
    public var isActive: Bool
    public var activeColor: Color
    public var cornerRadius: CGFloat
    public var content: () -> Content

    public init(
        isActive: Bool = false,
        activeColor: Color = BroadcastColors.cardHover,
        cornerRadius: CGFloat = 5,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.isActive = isActive
        self.activeColor = activeColor
        self.cornerRadius = cornerRadius
        self.content = content
    }

    public var body: some View {
        content()
            .background(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .fill(isActive ? activeColor.opacity(0.22) : BroadcastColors.surfaceBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(isActive ? activeColor.opacity(0.75) : BroadcastColors.borderMedium, lineWidth: 1)
            )
    }
}
