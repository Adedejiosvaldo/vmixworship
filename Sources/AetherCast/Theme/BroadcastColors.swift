import SwiftUI

public enum BroadcastColors {
    // Premium Broadcast Hardware Matte Surfaces (Blackmagic / DaVinci Slate)
    public static let canvasBg = Color(red: 0.082, green: 0.086, blue: 0.098)       // #151619 - Deep studio matte black
    public static let panelBg = Color(red: 0.110, green: 0.114, blue: 0.129)        // #1C1D21 - Precision chassis gray
    public static let surfaceBg = Color(red: 0.141, green: 0.145, blue: 0.165)      // #24252A - Inset panel
    public static let cardBg = Color(red: 0.165, green: 0.173, blue: 0.196)         // #2A2C32 - Elevated deck card
    public static let cardHover = Color(red: 0.200, green: 0.208, blue: 0.235)      // #33353C - Focused / Hovered
    
    // Strict Broadcast Tally Convention
    public static let programRed = Color(red: 0.86, green: 0.15, blue: 0.15)        // #DC2626 - Professional On-Air Crimson
    public static let previewGreen = Color(red: 0.12, green: 0.65, blue: 0.30)      // #1F8736 - Broadcast Standby Emerald
    public static let overlayAmber = Color(red: 0.85, green: 0.45, blue: 0.05)      // #D9730D - Overlay active
    
    // Colour semantics (do not mix):
    //   programRed   = on air / live only
    //   previewGreen = cued / standby only
    //   overlayAmber = overlays only
    //   accent       = UI selection, focus, and active control values only
    // Everything else is a neutral grey.
    public static let accent = Color(red: 0.25, green: 0.50, blue: 0.88)             // #4080E0 - Selection / focus blue
    public static let neutralAccent = Color(white: 0.85)                             // Silver (decorative graphics)
    
    // Precision Dividers & Borders
    public static let borderSubtle = Color.white.opacity(0.06)
    public static let borderMedium = Color.white.opacity(0.12)
    public static let borderBright = Color.white.opacity(0.22)
    
    // Professional Typography
    public static let textPrimary = Color(white: 0.95)                               // #F2F2F2
    public static let textSecondary = Color(white: 0.70)                             // #B3B3B3
    public static let textMuted = Color(white: 0.42)                                 // #6B6B6B
    
    // Audio VU Meter Levels (Standard Broadcast Peak Metering)
    public static let vuGreen = Color(red: 0.15, green: 0.75, blue: 0.35)
    public static let vuYellow = Color(red: 0.90, green: 0.75, blue: 0.10)
    public static let vuRed = Color(red: 0.88, green: 0.15, blue: 0.15)
    
    // Broadcast Hardware Cockpit Bezel & Specular Highlights
    public static let chassisBezel = Color(red: 0.065, green: 0.068, blue: 0.078)
    public static let chassisSpecular = Color.white.opacity(0.09)
    public static let tallyProgramGlow = Color(red: 0.86, green: 0.15, blue: 0.15).opacity(0.45)
    public static let tallyPreviewGlow = Color(red: 0.12, green: 0.65, blue: 0.30).opacity(0.45)
}

// MARK: - Broadcast Tactile Button Interactions (better-ui compliant)

/// Tactile hardware-grade button style adhering to better-ui specifications (0.96 scale on press, 120-150ms ease-out)
public struct BroadcastPressButtonStyle: ButtonStyle {
    public var scaleAmount: CGFloat
    public var duration: Double
    
    public init(scaleAmount: CGFloat = 0.96, duration: Double = 0.12) {
        self.scaleAmount = scaleAmount
        self.duration = duration
    }
    
    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scaleAmount : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(.easeOut(duration: duration), value: configuration.isPressed)
    }
}

public extension ButtonStyle where Self == BroadcastPressButtonStyle {
    static var broadcastPress: BroadcastPressButtonStyle {
        BroadcastPressButtonStyle()
    }
    static func broadcastPress(scale: CGFloat = 0.96, duration: Double = 0.12) -> BroadcastPressButtonStyle {
        BroadcastPressButtonStyle(scaleAmount: scale, duration: duration)
    }
}

// MARK: - ATEM-Style Illuminated Translucent Pushbutton Cap
public struct BroadcastHardwareKeycap<Content: View>: View {
    public var isActive: Bool
    public var activeColor: Color
    public var cornerRadius: CGFloat
    public var content: () -> Content
    
    public init(
        isActive: Bool = false,
        activeColor: Color = BroadcastColors.programRed,
        cornerRadius: CGFloat = 4,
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
                    .fill(
                        isActive ?
                            activeColor :
                            Color(red: 0.16, green: 0.17, blue: 0.19)
                    )
            )
            .overlay(
                // Translucent acrylic top highlight
                RoundedRectangle(cornerRadius: cornerRadius)
                    .stroke(
                        LinearGradient(
                            colors: [
                                isActive ? Color.white.opacity(0.6) : Color.white.opacity(0.25),
                                isActive ? activeColor.opacity(0.6) : Color.black.opacity(0.4)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: isActive ? activeColor.opacity(0.55) : Color.black.opacity(0.4),
                radius: isActive ? 6 : 2,
                y: isActive ? 0 : 1
            )
    }
}


