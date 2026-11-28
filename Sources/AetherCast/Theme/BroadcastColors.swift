import SwiftUI

/// Design tokens for AetherCast Studio — modeled on OpenCode's restrained dark
/// monochrome UI: pure carbon neutral surfaces, 1px hairline pane dividers,
/// tonal surface lifts for selection, and 6px status dots for live tally.
public enum BroadcastColors {
    // Pure Carbon Neutral Surface Ladder (no blue tint)
    public static let canvasBg = Color(white: 0.071)                                 // #121212 - Deep workspace canvas
    public static let panelBg = Color(white: 0.090)                                  // #171717 - Toolbar & split-pane background
    public static let surfaceBg = Color(white: 0.114)                                // #1D1D1D - Secondary surface / inset well
    public static let cardBg = Color(white: 0.145)                                   // #252525 - Active tab / pill / control fill
    public static let cardHover = Color(white: 0.180)                                // #2E2E2E - Hovered / emphasized control

    // Strict Broadcast Tally Status Dots & Borders (never used as loud row backgrounds)
    public static let programRed = Color(red: 0.88, green: 0.22, blue: 0.22)        // #E03838 - Live / On-Air indicator
    public static let previewGreen = Color(red: 0.20, green: 0.72, blue: 0.40)      // #33B866 - Preview / Cued indicator
    public static let overlayAmber = Color(red: 0.90, green: 0.58, blue: 0.12)      // #E6941F - Active overlay indicator

    // Monochrome Selection & High-Contrast Primary CTA
    public static let accent = Color(white: 0.26)                                    // Tonal selection fill (replaces royal blue)
    public static let neutralAccent = Color(white: 0.88)                             // Crisp off-white highlight
    public static let primaryActionBg = Color(white: 0.92)                           // #EBEBEB - High-contrast primary button fill
    public static let primaryActionFg = Color(white: 0.08)                           // #141414 - Dark ink on primary button

    // Precision 1px Hairline Dividers & Borders
    public static let borderSubtle = Color.white.opacity(0.06)
    public static let borderMedium = Color.white.opacity(0.10)
    public static let borderBright = Color.white.opacity(0.18)

    // Typography Hierarchy
    public static let textPrimary = Color(white: 0.93)                               // #EDEDED
    public static let textSecondary = Color(white: 0.64)                             // #A3A3A3
    public static let textMuted = Color(white: 0.42)                                 // #6B6B6B

    // Audio VU Meter Levels
    public static let vuGreen = Color(red: 0.20, green: 0.72, blue: 0.40)
    public static let vuYellow = Color(red: 0.90, green: 0.72, blue: 0.15)
    public static let vuRed = Color(red: 0.88, green: 0.22, blue: 0.22)

    // Compatibility tokens
    public static let chassisBezel = panelBg
    public static let chassisSpecular = Color.white.opacity(0.05)
    public static let tallyProgramGlow = programRed.opacity(0.25)
    public static let tallyPreviewGlow = previewGreen.opacity(0.25)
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
