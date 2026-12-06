import SwiftUI

/// The look of the operator's window. Outputs (projector, stage, stream) are never themed.
public enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    /// Warm nave-dark with brass — AetherCast's own look.
    case sanctuary
    /// True black (#060606) with white highlights. No colour except live red.
    case dark
    /// Light, with graphite highlights.
    case light

    public var id: String { rawValue }
    public static let storageKey = "appTheme"

    public var displayName: String {
        switch self {
        case .sanctuary: return "Sanctuary"
        case .dark: return "Black"
        case .light: return "Light"
        }
    }

    public var colorScheme: ColorScheme { self == .light ? .light : .dark }

    /// Read on every token access, so it is cached rather than hitting UserDefaults.
    nonisolated(unsafe) public private(set) static var current: AppTheme =
        AppTheme(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .sanctuary

    public static func apply(_ theme: AppTheme) {
        current = theme
    }
}

private func gray(_ v: Double) -> Color { Color(red: v, green: v, blue: v) }

/// Design tokens. Same names in every theme: sanctuary (warm brown-black, hymnal-paper text,
/// brass for selected/cued), dark (graphite) and light. Red is only ever for what is live.
public enum BroadcastColors {
    private static var t: AppTheme { AppTheme.current }

    // Surface ladder
    public static var canvasBg: Color {
        switch t { case .sanctuary: return Color(red: 0.078, green: 0.067, blue: 0.059)
                   case .dark: return gray(0.024)
                   case .light: return gray(0.925) }
    }
    public static var panelBg: Color {
        switch t { case .sanctuary: return Color(red: 0.102, green: 0.090, blue: 0.078)
                   case .dark: return gray(0.047)
                   case .light: return gray(0.965) }
    }
    public static var surfaceBg: Color {
        switch t { case .sanctuary: return Color(red: 0.129, green: 0.114, blue: 0.100)
                   case .dark: return gray(0.071)
                   case .light: return gray(1.0) }
    }
    public static var cardBg: Color {
        switch t { case .sanctuary: return Color(red: 0.161, green: 0.141, blue: 0.122)
                   case .dark: return gray(0.110)
                   case .light: return gray(0.905) }
    }
    public static var cardHover: Color {
        switch t { case .sanctuary: return Color(red: 0.200, green: 0.176, blue: 0.153)
                   case .dark: return gray(0.150)
                   case .light: return gray(0.865) }
    }

    // Tally — red is reserved for "the room sees this"
    public static let programRed = Color(red: 0.85, green: 0.29, blue: 0.23)
    public static var previewGreen: Color { t == .light ? Color(red: 0.30, green: 0.55, blue: 0.27) : Color(red: 0.49, green: 0.64, blue: 0.42) }
    public static var overlayAmber: Color { t == .light ? Color(red: 0.75, green: 0.50, blue: 0.10) : Color(red: 0.84, green: 0.62, blue: 0.30) }

    // Selection / cued / focus: brass in Sanctuary, the Mac's own accent colour otherwise.
    /// Highlight for selected / cued text and outlines.
    public static var brass: Color {
        switch t { case .sanctuary: return Color(red: 0.79, green: 0.63, blue: 0.35)
                   case .dark: return gray(0.96)
                   case .light: return gray(0.10) }
    }
    public static var brassSoft: Color {
        switch t { case .sanctuary: return brass.opacity(0.16)
                   case .dark: return Color.white.opacity(0.11)
                   case .light: return Color.black.opacity(0.07) }
    }
    /// Fill for native prominent controls (selected segments, primary buttons) — must carry white text.
    public static var controlTint: Color {
        switch t { case .sanctuary: return Color(red: 0.62, green: 0.48, blue: 0.24)
                   case .dark: return gray(0.32)
                   case .light: return gray(0.28) }
    }
    public static var accent: Color { brass }
    public static var neutralAccent: Color { textPrimary }
    /// Projector light (kept for slide rendering; the operator UI no longer glows).
    public static let projectorGlow = Color(red: 1.0, green: 0.86, blue: 0.62)

    // Primary action: high contrast against the surface
    public static var primaryActionBg: Color { textPrimary }
    public static var primaryActionFg: Color { t == .light ? .white : gray(0.10) }

    // Hairlines
    private static var lineBase: Color {
        switch t { case .sanctuary: return Color(red: 1, green: 0.93, blue: 0.82)
                   case .dark: return .white
                   case .light: return .black }
    }
    public static var borderSubtle: Color { lineBase.opacity(t == .light ? 0.08 : 0.06) }
    public static var borderMedium: Color { lineBase.opacity(t == .light ? 0.14 : 0.11) }
    public static var borderBright: Color { lineBase.opacity(t == .light ? 0.26 : 0.20) }

    // Type ladder
    public static var textPrimary: Color {
        switch t { case .sanctuary: return Color(red: 0.93, green: 0.90, blue: 0.85)
                   case .dark: return gray(0.93)
                   case .light: return gray(0.11) }
    }
    public static var textSecondary: Color {
        switch t { case .sanctuary: return Color(red: 0.80, green: 0.76, blue: 0.70)
                   case .dark: return gray(0.80)
                   case .light: return gray(0.26) }
    }
    public static var textMuted: Color {
        switch t { case .sanctuary: return Color(red: 0.62, green: 0.57, blue: 0.51)
                   case .dark: return gray(0.62)
                   case .light: return gray(0.42) }
    }

    // Audio meters
    public static var vuGreen: Color { previewGreen }
    public static var vuYellow: Color { overlayAmber }
    public static let vuRed = programRed
    /// Unlit meter segments and empty tracks.
    public static var track: Color { lineBase.opacity(t == .light ? 0.12 : 0.08) }

    // Compatibility tokens
    public static var chassisBezel: Color { panelBg }
    public static var chassisSpecular: Color { lineBase.opacity(0.05) }
    public static var tallyProgramGlow: Color { programRed.opacity(0.25) }
    public static var tallyPreviewGlow: Color { previewGreen.opacity(0.25) }
}

/// Fixed colours for pictures that leave the operator's screen: Program, projector,
/// stage monitor, recordings. Never use `BroadcastColors` in those views, because it
/// follows the app theme and would change what the room and the stream see.
public enum OutputColors {
    public static let text = Color(red: 0.93, green: 0.90, blue: 0.85)
    public static let textSecondary = Color(red: 0.80, green: 0.76, blue: 0.70)
    public static let textMuted = Color(red: 0.62, green: 0.57, blue: 0.51)
    public static let accent = Color(red: 0.79, green: 0.63, blue: 0.35)
    public static let amber = Color(red: 0.84, green: 0.62, blue: 0.30)
    public static let green = Color(red: 0.49, green: 0.64, blue: 0.42)
    public static let red = Color(red: 0.85, green: 0.29, blue: 0.23)
    public static let border = Color.white.opacity(0.20)
    public static let background = Color.black
}

/// Type: SF Pro for controls; New York (Apple's serif) for content —
/// song titles, scripture, the order of service — so it reads like a bulletin.
public enum TextSize: String, CaseIterable, Identifiable, Sendable {
    case standard, large, extraLarge
    public var id: String { rawValue }
    public static let storageKey = "textSize"
    public var displayName: String {
        switch self { case .standard: return "Standard"; case .large: return "Large"; case .extraLarge: return "Extra Large" }
    }
    var step: CGFloat {
        switch self { case .standard: return 0; case .large: return 2; case .extraLarge: return 4 }
    }
    nonisolated(unsafe) public private(set) static var current: TextSize =
        TextSize(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .large
    public static func apply(_ size: TextSize) { current = size }
}

public enum AetherType {
    public static func content(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size + TextSize.current.step, weight: weight, design: .serif)
    }
    /// `content` for native AppKit text fields.
    static func contentNSFont(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let pointSize = size + TextSize.current.step
        let system = NSFont.systemFont(ofSize: pointSize, weight: weight)
        return system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: pointSize) } ?? system
    }
    /// Control text. Nothing below 12pt, so labels read from arm's length.
    public static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let base: CGFloat = size < 12 ? 12 : (size == 12 ? 13 : size)
        return .system(size: base + TextSize.current.step, weight: weight)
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

// MARK: - Theme root

/// Wraps a window's content in the chosen theme. Changing the theme rebuilds the
/// content so every token is re-read, and sets the matching system appearance so
/// native controls, menus and the toolbar follow along.
public struct ThemedRoot<Content: View>: View {
    @AppStorage(AppTheme.storageKey) private var themeRaw = AppTheme.sanctuary.rawValue
    @AppStorage(TextSize.storageKey) private var sizeRaw = TextSize.large.rawValue
    private let content: () -> Content

    public init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    public var body: some View {
        let theme = AppTheme(rawValue: themeRaw) ?? .sanctuary
        let size = TextSize(rawValue: sizeRaw) ?? .large
        let _ = AppTheme.apply(theme)
        let _ = TextSize.apply(size)
        content()
            .id("\(theme.rawValue)-\(size.rawValue)")
            .tint(BroadcastColors.controlTint)
            .controlSize(size == .standard ? .regular : .large)
            .preferredColorScheme(theme.colorScheme)
    }
}
