import SwiftUI
import AppKit

/// The live presentation output (what is on the projector / slides input).
public struct SlideRendererView: View {
    @ObservedObject public var fusion: FusionEngine
    public var destination: SlideDestination

    public init(fusion: FusionEngine, destination: SlideDestination) {
        self.fusion = fusion
        self.destination = destination
    }

    public var body: some View {
        // Everything below crossfades: slide changes, blackout, logo and hide-text.
        ZStack {
            Color.black
            if fusion.isBlackout || !fusion.showsSlides(on: destination) {
                Color.black.transition(.opacity)
            } else if fusion.isLogoActive {
                LogoSlide(settings: ThemeStore.shared.logo, background: ThemeStore.shared.slides.background)
                    .transition(.opacity)
            } else {
                SlideCanvas(slide: fusion.activeSlide, itemType: fusion.activeItem?.type, showsText: !fusion.isTextCleared)
                    .environment(\.slideLiveSince, fusion.activeSlideStartedAt)
                    .id(fusion.activeSlide?.id)
                    .transition(.opacity)
            }
        }
        .environment(\.isLiveSlide, true)
        .animation(.easeInOut(duration: Self.fadeSeconds), value: fusion.activeSlide?.id)
        .animation(.easeInOut(duration: Self.fadeSeconds), value: fusion.isBlackout)
        .animation(.easeInOut(duration: Self.fadeSeconds), value: fusion.isLogoActive)
        .animation(.easeInOut(duration: Self.fadeSeconds), value: fusion.isTextCleared)
    }
    
    /// Length of the crossfade between slides.
    static let fadeSeconds = 0.4
}

/// Draws one slide: background, legibility vignette, then header / body / footer text.
/// Unset background and text style come from the theme for the item type.
public struct SlideCanvas: View {
    public var slide: PresentationSlide?
    public var itemType: ScheduleItemType?
    public var showsText: Bool = true
    @ObservedObject private var themes = ThemeStore.shared
    /// When the slide went live (for countdowns); nil in previews, which show the full time.
    @Environment(\.slideLiveSince) private var liveSince

    public init(slide: PresentationSlide?, itemType: ScheduleItemType?, showsText: Bool = true) {
        self.slide = slide
        self.itemType = itemType
        self.showsText = showsText
    }

    public var body: some View {
        let theme = themes.theme(for: itemType)
        let style = slide?.textStyle ?? theme.textStyle
        let background = slide?.background ?? theme.background
        let artwork: Artwork? = if case .artwork(let art) = background { art } else { nil }
        GeometryReader { geo in
            ZStack {
                SlideBackgroundView(background: background)
                    // The art sits on the right. Words on the right swap sides with it.
                    .scaleEffect(x: artwork != nil && style.horizontal == .right ? -1 : 1)

                if artwork != nil {
                    // Art is dimmed only behind the words.
                    if showsText, slide?.hasWords == true { Self.wordShade(style.horizontal, width: geo.size.width) }
                } else if !isFullBleed {
                    // Dim the edges for text legibility, but not on imported pages or videos.
                    RadialGradient(
                        colors: [Color.clear, Color.black.opacity(0.6)],
                        center: .center,
                        startRadius: geo.size.width * 0.1,
                        endRadius: max(geo.size.width, geo.size.height) * 0.75
                    )
                }
                
                if let slide, slide.isCountdown {
                    CountdownText(slide: slide, since: liveSince, style: style)
                }

                if showsText, let slide {
                    let h = geo.size.height
                    let hasHeader = slide.headerText?.isEmpty == false
                    let hasFooter = slide.footerText?.isEmpty == false
                    // A countdown's words always sit under the clock.
                    let position = slide.isCountdown ? .middle : style.vertical
                    // Headings and credits stay modest when the main words are made very large.
                    let smallScale = min(style.sizeScale, 1.6)
                    VStack(spacing: h * 0.02) {
                        if let header = slide.headerText, hasHeader {
                            Text(header.uppercased())
                                .font(Self.font(style, size: h * 0.045 * smallScale, bold: true))
                                .tracking(2)
                                .multilineTextAlignment(style.horizontal.text)
                                .foregroundColor(.white.opacity(0.75))
                                .frame(maxWidth: .infinity, alignment: style.horizontal.frame)
                                .padding(.top, h * 0.04)
                        }
                        if position != .top { Spacer(minLength: 0) }
                        if slide.isCountdown { Spacer(minLength: h * 0.3) }
                        Text(slide.languages.first)
                            .font(Self.font(style, size: h * 0.085 * style.sizeScale, bold: style.isBold))
                            .multilineTextAlignment(style.horizontal.text)
                            .lineSpacing(h * 0.012)
                            .minimumScaleFactor(min(0.4, 0.4 / style.sizeScale))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.9), radius: h * 0.012, x: 0, y: h * 0.004)
                            .frame(maxWidth: .infinity, alignment: style.horizontal.frame)
                            .padding(.top, position == .top && !hasHeader ? h * 0.07 : 0)
                            .padding(.bottom, position == .bottom && !hasFooter ? h * 0.07 : 0)
                            .layoutPriority(1)
                        if let second = slide.languages.second {
                            // The second language: smaller, in italics, under the first.
                            Text(second)
                                .font(Self.font(style, size: h * 0.085 * style.sizeScale * 0.62, bold: false).italic())
                                .multilineTextAlignment(style.horizontal.text)
                                .lineSpacing(h * 0.008)
                                .minimumScaleFactor(0.4)
                                .foregroundColor(.white.opacity(0.86))
                                .shadow(color: .black.opacity(0.9), radius: h * 0.01, x: 0, y: h * 0.003)
                                .frame(maxWidth: .infinity, alignment: style.horizontal.frame)
                        }
                        if position != .bottom { Spacer(minLength: 0) }
                        if let footer = slide.footerText, hasFooter {
                            Text(footer)
                                .font(Self.font(style, size: h * 0.032 * smallScale, bold: false))
                                .multilineTextAlignment(style.horizontal.text)
                                .foregroundColor(.white.opacity(0.7))
                                .frame(maxWidth: .infinity, alignment: style.horizontal.frame)
                                .padding(.bottom, h * 0.03)
                        }
                    }
                    .padding(.horizontal, geo.size.width * 0.07)
                    // Beside art, the words keep to their own side.
                    .padding(artwork == nil || style.horizontal == .center ? [] : (style.horizontal == .left ? .trailing : .leading),
                             geo.size.width * 0.24)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .clipped()
    }

    private static func wordShade(_ side: SlideTextAlignment, width: CGFloat) -> some View {
        Group {
            if side == .center {
                RadialGradient(colors: [.black.opacity(0.58), .black.opacity(0.46), .black.opacity(0.12)],
                               center: .center, startRadius: 0, endRadius: width * 0.6)
            } else {
                LinearGradient(stops: [.init(color: .black.opacity(0.62), location: 0), .init(color: .black.opacity(0.46), location: 0.5),
                                       .init(color: .black.opacity(0.26), location: 0.66), .init(color: .clear, location: 0.8)],
                               startPoint: side == .left ? .leading : .trailing, endPoint: side == .left ? .trailing : .leading)
            }
        }
    }

    private var isFullBleed: Bool {
        switch slide?.background {
        case .document, .feature: return true
        default: return false
        }
    }
    
    static func font(_ style: SlideTextStyle, size: CGFloat, bold: Bool) -> Font {
        let size = max(6, size)
        if let name = style.fontName {
            return Font.custom(name, size: size).weight(bold ? .bold : .regular)
        }
        return .system(size: size, weight: bold ? .bold : .regular, design: .rounded)
    }
}

/// Renders a slide background: motion loop, still image, looping muted video, or a solid colour.
public struct SlideBackgroundView: View {
    public var background: SlideBackground
    @Environment(\.isOffscreenRender) private var isOffscreenRender
    @Environment(\.isLiveSlide) private var isLiveSlide

    public init(background: SlideBackground) {
        self.background = background
    }

    public var body: some View {
        switch background {
        case .motion(let index):
            MotionBackgroundView(pattern: SyntheticPatternType(rawValue: index) ?? .celestialNebula, animated: true)
        case .image(let url):
            if let image = MediaImageCache.image(at: url) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                Color.black
            }
        case .video(let url):
            if isOffscreenRender {
                if let frame = VideoPlayerEngine.shared.currentBackgroundFrame(url: url) {
                    Image(decorative: frame, scale: 1, orientation: .up)
                        .resizable()
                        .scaledToFill()
                } else {
                    Color.black
                }
            } else if let player = VideoPlayerEngine.shared.backgroundPlayer(url: url) {
                VideoFilePlayerRepresentable(player: player)
            } else {
                Color.black
            }
        case .color(let hex):
            Color(hex: hex)
        case .artwork(let art):
            // Still in thumbnails and Preview: a long song would draw dozens of them at once.
            ArtworkView(artwork: art, animated: isLiveSlide)
        case .document(let url):
            ZStack {
                Color.black
                if let image = MediaImageCache.image(at: url) {
                    Image(nsImage: image).resizable().scaledToFit()
                }
            }
        case .feature(let url):
            ZStack {
                Color.black
                if isOffscreenRender {
                    if let frame = VideoPlayerEngine.shared.currentFeatureFrame(url: url) {
                        Image(decorative: frame, scale: 1, orientation: .up).resizable().scaledToFit()
                    }
                } else if let player = VideoPlayerEngine.shared.featurePlayer(url: url) {
                    VideoFilePlayerRepresentable(player: player)
                }
            }
        }
    }
}

/// Big "mm:ss" that counts down from when the slide went live, then holds at 0:00.
private struct CountdownText: View {
    let slide: PresentationSlide
    let since: Date?
    let style: SlideTextStyle
    
    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            GeometryReader { geo in
                let remaining = slide.countdownRemaining(since: since, now: context.date) ?? 0
                Text(String(format: "%d:%02d", remaining / 60, remaining % 60))
                    .monospacedDigit()
                    .font(SlideCanvas.font(style, size: geo.size.height * 0.24 * style.sizeScale, bold: true))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.8), radius: geo.size.height * 0.015)
                    .frame(width: geo.size.width, height: geo.size.height * 0.62)
            }
        }
    }
}

private struct SlideLiveSinceKey: EnvironmentKey {
    static let defaultValue: Date? = nil
}

private struct IsLiveSlideKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True only where the live slide is drawn, so that's the only place art moves.
    var isLiveSlide: Bool {
        get { self[IsLiveSlideKey.self] }
        set { self[IsLiveSlideKey.self] = newValue }
    }

    /// When the slide being drawn went live; drives countdown slides.
    var slideLiveSince: Date? {
        get { self[SlideLiveSinceKey.self] }
        set { self[SlideLiveSinceKey.self] = newValue }
    }
}

/// Decoded background images, so slides don't re-read files on every frame.
@MainActor
enum MediaImageCache {
    private static var images: [URL: NSImage] = [:]

    static func image(at url: URL) -> NSImage? {
        if let cached = images[url] { return cached }
        guard let image = NSImage(contentsOf: url) else { return nil }
        images[url] = image
        return image
    }
}

public extension Color {
    /// "#RRGGBB" → Color (black if malformed).
    init(hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt64(digits, radix: 16) ?? 0
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }

    /// Color → "#RRGGBB".
    var hexString: String {
        let c = NSColor(self).usingColorSpace(.sRGB) ?? .black
        return String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }
}

/// The church logo, centred, over the theme background or black.
struct LogoSlide: View {
    let settings: LogoSettings
    let background: SlideBackground
    
    var body: some View {
        GeometryReader { geo in
            ZStack {
                if settings.usesThemeBackground {
                    SlideBackgroundView(background: background)
                } else {
                    Color.black
                }
                if let url = settings.imageURL, let image = MediaImageCache.image(at: url) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width * settings.size, height: geo.size.height * 0.8)
                } else {
                    Image(systemName: "cross.fill")
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(.white.opacity(0.9))
                        .shadow(color: .black.opacity(0.8), radius: 8)
                        .frame(height: geo.size.height * 0.5)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}
