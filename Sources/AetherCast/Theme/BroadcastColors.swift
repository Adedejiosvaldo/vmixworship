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
    public static let overlayAmber = Color(red: 0.85, green: 0.45, blue: 0.05)      // #D9730D - Tungsten / DSK Keyer Active
    
    // Clean Muted Functional Accents (Subtle, non-garish)
    public static let neutralAccent = Color(white: 0.85)                             // Clean studio silver
    public static let cueActive = Color(white: 0.95)                                 // Crisp studio white
    public static let cueCyan = Color(white: 0.80)                                   // Clean silver accent
    public static let worshipPurple = Color(white: 0.70)                             // Clean slate accent
    public static let scriptureGold = Color(white: 0.85)                             // Clean muted highlight
    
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
}
