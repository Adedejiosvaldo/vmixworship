import SwiftUI

public enum BroadcastColors {
    // Backgrounds
    public static let canvasBg = Color(red: 0.055, green: 0.063, blue: 0.078)      // #0E1014
    public static let panelBg = Color(red: 0.086, green: 0.098, blue: 0.122)       // #16191F
    public static let surfaceBg = Color(red: 0.122, green: 0.137, blue: 0.169)     // #1F232B
    public static let cardBg = Color(red: 0.153, green: 0.173, blue: 0.212)        // #272C36
    public static let cardHover = Color(red: 0.188, green: 0.212, blue: 0.259)     // #303642
    
    // Tally Broadcast Accents
    public static let programRed = Color(red: 1.0, green: 0.18, blue: 0.25)        // #FF2E40 - On Air
    public static let previewGreen = Color(red: 0.0, green: 0.88, blue: 0.45)      // #00E073 - Standby Cued
    public static let overlayAmber = Color(red: 1.0, green: 0.70, blue: 0.0)       // #FFB300 - DSK Overlays
    public static let cueCyan = Color(red: 0.0, green: 0.75, blue: 1.0)            // #00C0FF - Quick Cue
    public static let worshipPurple = Color(red: 0.65, green: 0.35, blue: 1.0)     // #A659FF - EasyWorship Slide
    public static let scriptureGold = Color(red: 1.0, green: 0.82, blue: 0.35)     // #FFD159 - Scripture Verse
    
    // Borders & Dividers
    public static let borderSubtle = Color.white.opacity(0.08)
    public static let borderMedium = Color.white.opacity(0.15)
    public static let borderBright = Color.white.opacity(0.28)
    
    // Text
    public static let textPrimary = Color.white
    public static let textSecondary = Color(white: 0.75)
    public static let textMuted = Color(white: 0.48)
    
    // Audio VU Meter Colors
    public static let vuGreen = Color(red: 0.0, green: 0.88, blue: 0.45)
    public static let vuYellow = Color(red: 1.0, green: 0.85, blue: 0.0)
    public static let vuRed = Color(red: 1.0, green: 0.18, blue: 0.25)
}
