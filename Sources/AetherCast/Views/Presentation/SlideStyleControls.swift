import SwiftUI
import AppKit
import AVFoundation

/// Grid for choosing a slide background: motion loops, imported media, or a colour.
/// With `allowsThemeDefault`, a "Theme" tile clears the override (nil).
struct BackgroundPicker: View {
    @Binding var selection: SlideBackground?
    var allowsThemeDefault: Bool = false
    var themeBackground: SlideBackground? = nil
    @ObservedObject private var media = MediaLibrary.shared
    @State private var customColor: Color = .black

    private static let motionPatterns = SyntheticPatternType.backgrounds

    private var chosenArt: Artwork? {
        if case .artwork(let art) = selection { return art }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                if allowsThemeDefault, let themeBackground {
                    tile(label: "Theme", isSelected: selection == nil) {
                        SlideBackgroundView(background: themeBackground)
                            .overlay(Text("Theme").font(.system(size: 12, weight: .semibold)).foregroundColor(.white))
                    } action: { selection = nil }
                }
                ForEach(Artwork.Design.allCases) { design in
                    let art = chosenArt?.design == design ? chosenArt! : Artwork(design)
                    tile(label: design.title, isSelected: chosenArt?.design == design) {
                        ArtworkView(artwork: art, animated: false)
                    } action: { selection = .artwork(art) }
                }
                ForEach(Self.motionPatterns) { pattern in
                    let background = SlideBackground.motion(pattern.rawValue)
                    tile(label: pattern.shortTitle, isSelected: selection == background) {
                        MotionBackgroundView(pattern: pattern, animated: false)
                    } action: { selection = background }
                }
                ForEach(media.items) { item in
                    tile(label: item.name, isSelected: selection == item.background) {
                        MediaThumbnail(item: item)
                    } action: { selection = item.background }
                    .contextMenu {
                        Button("Remove from Library") {
                            media.remove(item)
                            ThemeStore.shared.mediaRemoved(item.background)
                        }
                    }
                }
            }
            if let art = chosenArt {
                ArtworkControls(artwork: art) { selection = .artwork($0) }
            }
            HStack(spacing: 10) {
                Button(action: {
                    if let first = media.importWithPanel().first { selection = first.background }
                }) {
                    Label("Import Image or Video…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(.themed)

                ColorPicker("Solid colour", selection: Binding(
                    get: { customColor },
                    set: { customColor = $0; selection = .color($0.hexString) }
                ), supportsOpacity: false)
                .font(.system(size: 12))
                .foregroundColor(BroadcastColors.textPrimary)

                if case .color(let hex) = selection {
                    Text(hex)
                        .font(.system(size: 12))
                        .foregroundColor(BroadcastColors.textSecondary)
                }
            }
        }
        .onAppear {
            if case .color(let hex) = selection { customColor = Color(hex: hex) }
        }
    }

    private func tile<Preview: View>(label: String, isSelected: Bool, @ViewBuilder preview: () -> Preview, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                preview()
                    .aspectRatio(16/9, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                Text(label)
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textPrimary)
                    .lineLimit(1)
            }
            .padding(4)
            .background(BroadcastColors.surfaceBg)
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(isSelected ? BroadcastColors.accent : BroadcastColors.borderSubtle, lineWidth: isSelected ? 2 : 1)
            )
        }
        .buttonStyle(.plain)
    }
}

/// Colours for a piece of art, and a button that draws a new one.
struct ArtworkControls: View {
    let artwork: Artwork
    let onChange: (Artwork) -> Void
    /// The version before the last "Draw a New One", so a favourite isn't lost.
    @State private var previous: Artwork?

    var body: some View {
        HStack(spacing: 10) {
            Picker("Colours", selection: Binding(
                get: { min(max(0, artwork.palette), artwork.design.palettes.count - 1) },
                set: { var art = artwork; art.palette = $0; onChange(art) }
            )) {
                ForEach(Array(artwork.design.palettes.enumerated()), id: \.offset) { Text($1).tag($0) }
            }
            .fixedSize()
            Button("Draw a New One") {
                previous = artwork
                onChange(artwork.newVersion())
            }
            .buttonStyle(.themed)
            .help("Draw this design again, differently. It's saved with your slides.")
            if let previous, previous.design == artwork.design, previous.seed != artwork.seed {
                Button("Go Back") {
                    onChange(previous)
                    self.previous = nil
                }
                .buttonStyle(.themed)
                .help("Bring back the one before")
            }
        }
        .font(AetherType.ui(13))
        .foregroundColor(BroadcastColors.textPrimary)
    }
}

/// Ready-made looks: art with the font and text position made for it.
struct SignatureThemes: View {
    @ObservedObject var themes: ThemeStore
    @State private var design: Artwork.Design?
    @State private var artwork = Artwork(.mendedGold)
    /// Both themes as they were before the last change, for Undo.
    @State private var before: (scripture: PresentationTheme, slides: PresentationTheme)?

    private var shown: Artwork {
        if design != nil { return artwork }
        if case .artwork(let art) = themes.scripture.background { return art }
        if case .artwork(let art) = themes.slides.background { return art }
        return artwork
    }

    var body: some View {
        let art = shown
        let look = PresentationTheme(background: .artwork(art), textStyle: art.design.textStyle)
        SettingsGroup(title: "Signature themes",
                      footnote: "Each one is drawn by AetherCast, with its own font and layout. Nothing changes until you press a Use button. Slides already on screen change straight away.") {
            HStack(alignment: .top, spacing: 16) {
                ThemeSample(theme: look)
                    .frame(width: 400)
                VStack(alignment: .leading, spacing: 12) {
                    Text(art.design.title)
                        .font(AetherType.ui(18, .semibold))
                        .foregroundColor(BroadcastColors.textPrimary)
                    Text("Font: \(look.textStyle.fontName ?? "System")").settingsNote()
                    ArtworkControls(artwork: art) { pick($0) }
                        .id(art.design)
                    HStack(spacing: 8) {
                        Button("Use for Scripture") { apply { themes.scripture = look } }
                            .disabled(themes.scripture == look)
                        Button("Use for Songs & Slides") { apply { themes.slides = look } }
                            .disabled(themes.slides == look)
                    }
                    .buttonStyle(.themed)
                    if before != nil {
                        Button("Undo") {
                            if let before { themes.scripture = before.scripture; themes.slides = before.slides }
                            before = nil
                        }
                        .buttonStyle(.themed)
                        .help("Put both themes back as they were")
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(Artwork.Design.allCases) { option in
                    let isSelected = option == art.design
                    let sample = isSelected ? art : Artwork(option)
                    Button { pick(sample) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            ArtworkView(artwork: sample, animated: false)
                                .aspectRatio(16/9, contentMode: .fit)
                                .clipShape(RoundedRectangle(cornerRadius: 5))
                                .overlay(RoundedRectangle(cornerRadius: 5)
                                    .stroke(isSelected ? BroadcastColors.accent : BroadcastColors.borderMedium, lineWidth: isSelected ? 3 : 1))
                            Text(option.title)
                                .font(AetherType.ui(13, isSelected ? .semibold : .regular))
                                .foregroundColor(BroadcastColors.textPrimary)
                                .lineLimit(1)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    private func pick(_ art: Artwork) {
        artwork = art
        design = art.design
    }

    private func apply(_ change: () -> Void) {
        before = (themes.scripture, themes.slides)
        change()
    }
}

/// A verse drawn in a theme that isn't in use yet.
struct ThemeSample: View {
    let theme: PresentationTheme

    var body: some View {
        SlideCanvas(slide: PresentationSlide(
            title: "Psalm 46:10",
            bodyText: "Be still, and know that I am God: I will be exalted among the heathen, I will be exalted in the earth.",
            headerText: "Psalm 46:10", footerText: "KJV",
            background: theme.background, textStyle: theme.textStyle
        ), itemType: .scripture)
        .aspectRatio(16/9, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 5))
    }
}

/// Still preview for a media item (first frame for videos).
struct MediaThumbnail: View {
    let item: MediaItem
    @State private var thumbnail: NSImage?

    var body: some View {
        ZStack {
            Color.black
            if let thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFill()
            }
            if item.kind == .video {
                Image(systemName: "play.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .clipped()
        .task(id: item.url) {
            thumbnail = item.kind == .image
                ? MediaImageCache.image(at: item.url)
                : await Self.videoThumbnail(item.url)
        }
    }

    private static func videoThumbnail(_ url: URL) async -> NSImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 320, height: 180)
        guard let image = try? await generator.image(at: .zero).image else { return nil }
        return NSImage(cgImage: image, size: .zero)
    }
}

extension SyntheticPatternType {
    /// Title without the parenthetical mood, for compact tiles.
    var shortTitle: String {
        title.components(separatedBy: " (").first ?? title
    }
}

// MARK: - Settings → Slide Themes

struct ThemeSettings: View {
    @ObservedObject var themes: ThemeStore
    @ObservedObject var media: MediaLibrary

    var body: some View {
        SettingsGroup(title: "Logo", footnote: "Shown when you press Logo in the Presentation tab. PNGs keep their transparent background.") {
            HStack(alignment: .top, spacing: 16) {
                LogoSlide(settings: themes.logo, background: themes.slides.background)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(width: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Button(themes.logo.imageURL == nil ? "Choose Logo Image…" : "Change…") { chooseLogo() }
                        if themes.logo.imageURL != nil {
                            Button("Use Cross Symbol") { themes.logo.imageURL = nil }
                        }
                    }
                    if let url = themes.logo.imageURL {
                        Text(url.lastPathComponent)
                            .settingsNote()
                            .lineLimit(1)
                    }
                    HStack {
                        Text("Size").font(AetherType.ui(13))
                        Slider(value: $themes.logo.size, in: 0.15...0.9).frame(width: 180)
                    }
                    Toggle("Show over the slides background (off = black)", isOn: $themes.logo.usesThemeBackground)
                        .toggleStyle(.checkbox)
                        .font(AetherType.ui(13))
                }
            }
        }
        
        SignatureThemes(themes: themes)

        Text("Slides use these unless you give a slide its own background or font in the editor.")
            .settingsNote()
        themeEditor(title: "Scripture", theme: $themes.scripture, sample: PresentationSlide(
            title: "John 3:16",
            bodyText: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.",
            headerText: "John 3:16",
            footerText: "KJV"
        ), type: .scripture)
        themeEditor(title: "Songs & slides", theme: $themes.slides, sample: PresentationSlide(
            title: "Verse 1",
            bodyText: "Amazing grace, how sweet the sound\nThat saved a wretch like me",
            headerText: "Verse 1"
        ), type: .song)
    }

    private func chooseLogo() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose your church logo"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        themes.logo.imageURL = url
    }
    
    private func themeEditor(title: String, theme: Binding<PresentationTheme>, sample: PresentationSlide, type: ScheduleItemType) -> some View {
        SettingsGroup(title: title) {
            HStack(alignment: .top, spacing: 16) {
                SlideCanvas(slide: sample, itemType: type)
                    .aspectRatio(16/9, contentMode: .fit)
                    .frame(width: 260)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                VStack(alignment: .leading, spacing: 10) {
                    TextFormatBar(style: theme.textStyle, isStacked: true)
                }
            }
            BackgroundPicker(selection: Binding(
                get: { theme.wrappedValue.background },
                set: { if let value = $0 { theme.wrappedValue.background = value } }
            ))
        }
    }
}
