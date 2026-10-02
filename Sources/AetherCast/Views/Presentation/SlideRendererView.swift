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
        if fusion.isBlackout || !fusion.showsSlides(on: destination) {
            Color.black
        } else if fusion.isLogoActive {
            ZStack {
                SlideBackgroundView(background: ThemeStore.shared.slides.background)
                Image(systemName: "cross.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundColor(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.8), radius: 8)
                    .padding(60)
            }
        } else {
            SlideCanvas(slide: fusion.activeSlide, itemType: fusion.activeItem?.type, showsText: !fusion.isTextCleared)
        }
    }
}

/// Draws one slide: background, legibility vignette, then header / body / footer text.
/// Unset background and text style come from the theme for the item type.
public struct SlideCanvas: View {
    public var slide: PresentationSlide?
    public var itemType: ScheduleItemType?
    public var showsText: Bool = true
    @ObservedObject private var themes = ThemeStore.shared

    public init(slide: PresentationSlide?, itemType: ScheduleItemType?, showsText: Bool = true) {
        self.slide = slide
        self.itemType = itemType
        self.showsText = showsText
    }

    public var body: some View {
        let theme = themes.theme(for: itemType)
        let style = slide?.textStyle ?? theme.textStyle
        GeometryReader { geo in
            ZStack {
                SlideBackgroundView(background: slide?.background ?? theme.background)

                RadialGradient(
                    colors: [Color.clear, Color.black.opacity(0.6)],
                    center: .center,
                    startRadius: geo.size.width * 0.1,
                    endRadius: max(geo.size.width, geo.size.height) * 0.75
                )

                if showsText, let slide {
                    let h = geo.size.height
                    VStack(spacing: h * 0.02) {
                        if let header = slide.headerText, !header.isEmpty {
                            Text(header.uppercased())
                                .font(Self.font(style, size: h * 0.045 * style.sizeScale, bold: true))
                                .tracking(2)
                                .foregroundColor(.white.opacity(0.75))
                                .padding(.top, h * 0.04)
                        }
                        Spacer(minLength: 0)
                        Text(slide.bodyText)
                            .font(Self.font(style, size: h * 0.085 * style.sizeScale, bold: style.isBold))
                            .multilineTextAlignment(.center)
                            .lineSpacing(h * 0.012)
                            .minimumScaleFactor(0.4)
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.9), radius: h * 0.012, x: 0, y: h * 0.004)
                            .padding(.horizontal, geo.size.width * 0.07)
                        Spacer(minLength: 0)
                        if let footer = slide.footerText, !footer.isEmpty {
                            Text(footer)
                                .font(Self.font(style, size: h * 0.032 * style.sizeScale, bold: false))
                                .foregroundColor(.white.opacity(0.7))
                                .padding(.bottom, h * 0.03)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
            }
        }
        .clipped()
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
        }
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
