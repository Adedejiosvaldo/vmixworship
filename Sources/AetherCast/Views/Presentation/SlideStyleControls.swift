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

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                if allowsThemeDefault, let themeBackground {
                    tile(label: "Theme", isSelected: selection == nil) {
                        SlideBackgroundView(background: themeBackground)
                            .overlay(Text("Theme").font(.system(size: 12, weight: .semibold)).foregroundColor(.white))
                    } action: { selection = nil }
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
            HStack(spacing: 10) {
                Button(action: {
                    if let first = media.importWithPanel().first { selection = first.background }
                }) {
                    Label("Import Image or Video…", systemImage: "square.and.arrow.down")
                }
                .buttonStyle(BroadcastActionButtonStyle())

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

/// Font family, size and weight for slide text.
struct TextStyleControls: View {
    @Binding var style: SlideTextStyle

    private static let families = NSFontManager.shared.availableFontFamilies

    var body: some View {
        HStack(spacing: 14) {
            Picker("Font", selection: $style.fontName) {
                Text("System Rounded").tag(String?.none)
                Divider()
                ForEach(Self.families, id: \.self) { family in
                    Text(family).tag(Optional(family))
                }
            }
            .frame(width: 240)

            HStack(spacing: 6) {
                Text("Size")
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textPrimary)
                Slider(value: $style.sizeScale, in: 0.5...1.6)
                    .frame(width: 110)
                Text("\(Int(style.sizeScale * 100))%")
                    .monospacedDigit()
                    .font(.system(size: 12))
                    .foregroundColor(BroadcastColors.textSecondary)
                    .frame(width: 40, alignment: .trailing)
            }

            Toggle("Bold", isOn: $style.isBold)
                .toggleStyle(.checkbox)
                .font(.system(size: 12))
        }
        .font(.system(size: 12))
    }
}

extension SyntheticPatternType {
    /// Title without the parenthetical mood, for compact tiles.
    var shortTitle: String {
        title.components(separatedBy: " (").first ?? title
    }
}

// MARK: - Settings → Themes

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
                            .buttonStyle(BroadcastActionButtonStyle())
                        if themes.logo.imageURL != nil {
                            Button("Use Cross Symbol") { themes.logo.imageURL = nil }
                                .buttonStyle(BroadcastActionButtonStyle())
                        }
                    }
                    if let url = themes.logo.imageURL {
                        Text(url.lastPathComponent)
                            .font(.system(size: 12))
                            .foregroundColor(BroadcastColors.textSecondary)
                            .lineLimit(1)
                    }
                    HStack {
                        Text("Size").font(.system(size: 12))
                        Slider(value: $themes.logo.size, in: 0.15...0.9).frame(width: 180)
                    }
                    Toggle("Show over the slides background (off = black)", isOn: $themes.logo.usesThemeBackground)
                        .toggleStyle(.checkbox)
                        .font(.system(size: 12))
                }
            }
        }
        
        Text("Slides use these unless you give a slide its own background or font in the editor.")
            .font(.system(size: 12))
            .foregroundColor(BroadcastColors.textSecondary)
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
                    Text("Text")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(BroadcastColors.textSecondary)
                    TextStyleControls(style: theme.textStyle)
                }
            }
            Text("Background")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(BroadcastColors.textSecondary)
            BackgroundPicker(selection: Binding(
                get: { theme.wrappedValue.background },
                set: { if let value = $0 { theme.wrappedValue.background = value } }
            ))
        }
    }
}
