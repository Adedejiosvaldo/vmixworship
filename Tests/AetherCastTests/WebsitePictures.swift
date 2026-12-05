import SwiftUI
import AppKit
import CoreText
import Testing

@testable import AetherCast

/// Draws the website's pictures from the real app, with public-domain words only. Slides
/// use the website's own font, so run `npm install` in `website` first:
///
///     WEBSITE_PICTURES="$PWD/website/src/assets" swift test --filter testWebsitePictures
@Test("Website pictures", .enabled(if: ProcessInfo.processInfo.environment["WEBSITE_PICTURES"] != nil))
@MainActor
func testWebsitePictures() throws {
    let out = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["WEBSITE_PICTURES"]), isDirectory: true)
    try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

    // Only for this run: the app's themes keep their own fonts.
    let fontFile = out.appendingPathComponent("../../node_modules/@fontsource-variable/mona-sans/files/mona-sans-latin-wdth-normal.woff2").standardizedFileURL
    let descriptors = try #require(CTFontManagerCreateFontDescriptorsFromURL(fontFile as CFURL) as? [CTFontDescriptor])
    let family = try #require(descriptors.first.flatMap { CTFontDescriptorCopyAttribute($0, kCTFontFamilyNameAttribute) as? String })
    #expect(CTFontManagerRegisterFontsForURL(fontFile as CFURL, .process, nil))
    defer { CTFontManagerUnregisterFontsForURL(fontFile as CFURL, .process, nil) }
    try #require(NSFont(descriptor: NSFontDescriptor(fontAttributes: [.family: family]), size: 20)?.familyName == family)
    func siteStyle(_ design: Artwork.Design) -> SlideTextStyle {
        var style = design.textStyle
        style.fontName = family
        return style
    }

    func save(_ name: String, width: CGFloat, height: CGFloat, scale: CGFloat = 1, @ViewBuilder _ view: () -> some View) throws {
        let renderer = ImageRenderer(content: view().frame(width: width, height: height).environment(\.colorScheme, .dark))
        renderer.scale = scale
        let image = try #require(renderer.cgImage)
        try write(image, name)
    }
    /// JPEG keeps the repository small; the site makes its own web sizes from these.
    func write(_ image: CGImage, _ name: String) throws {
        let jpeg = try #require(NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.9]))
        try jpeg.write(to: out.appendingPathComponent("\(name).jpg"))
    }

    func verses(_ book: String, _ chapter: Int, _ numbers: ClosedRange<Int>) throws -> ScheduleItem {
        let all = BibleEngine.shared.getVersesForChapter(book: book, chapter: chapter)
        return try #require(ScheduleItem.scripture(all.filter { numbers.contains($0.verse) }))
    }

    // The art on its own, and as a finished slide in its own font and layout.
    let passages: [Artwork.Design: (String, Int, Int)] = [
        .mendedGold: ("Psalms", 147, 3), .stainedLight: ("Psalms", 119, 105), .veil: ("Hebrews", 10, 19),
        .livingWater: ("Psalms", 23, 2), .oliveGrove: ("Psalms", 52, 8), .indigoCloth: ("Psalms", 139, 14),
        .heavens: ("Psalms", 19, 1), .harvest: ("Psalms", 126, 5)
    ]
    for design in Artwork.Design.allCases {
        let art = Artwork(design, seed: 7)
        try save("art-\(design.rawValue)", width: 2400, height: 1350) { ArtworkView(artwork: art, animated: false) }
        let passage = try #require(passages[design])
        var slide = try #require(try verses(passage.0, passage.1, passage.2...passage.2).slides.first)
        slide.background = .artwork(art)
        slide.textStyle = siteStyle(design)
        try save("slide-\(design.rawValue)", width: 1600, height: 900) { SlideCanvas(slide: slide, itemType: .scripture) }
    }

    // The order of service.
    var song = ScheduleItem.song(Song(title: "Amazing Grace", author: "John Newton", sections: [
        SongSection(type: .verse, number: 1, lyrics: "Amazing grace, how sweet the sound\nThat saved a wretch like me"),
        SongSection(type: .verse, number: 1, lyrics: "I once was lost, but now am found\nWas blind, but now I see"),
        SongSection(type: .verse, number: 2, lyrics: "’Twas grace that taught my heart to fear\nAnd grace my fears relieved")
    ]))
    for i in song.slides.indices {
        song.slides[i].background = .artwork(Artwork(.heavens, seed: 7))
        song.slides[i].textStyle = siteStyle(.heavens)
    }
    func inTheme(_ item: ScheduleItem, _ design: Artwork.Design) -> ScheduleItem {
        var item = item
        for i in item.slides.indices {
            item.slides[i].background = .artwork(Artwork(design, seed: 7))
            item.slides[i].textStyle = siteStyle(design)
        }
        return item
    }
    let psalm = inTheme(try verses("Psalms", 23, 1...4), .livingWater)
    let john = inTheme(try verses("John", 3, 16...17), .veil)

    let state = AppState(fusion: FusionEngine())
    state.inputs = [
        VideoInput(channelIndex: 1, name: "Slides", type: .presentation),
        VideoInput(channelIndex: 2, name: "Sunrise Cross", type: .motionLoop, motionSeed: SyntheticPatternType.sunriseCross.rawValue),
        VideoInput(channelIndex: 3, name: "Aurora", type: .motionLoop, motionSeed: SyntheticPatternType.aurora.rawValue),
        VideoInput(channelIndex: 4, name: "Golden Bokeh", type: .motionLoop, motionSeed: SyntheticPatternType.goldenBokeh.rawValue)
    ]
    state.programInputIndex = 1
    state.previewInputIndex = 2
    state.fusion.schedule = [song, psalm, john]

    // One slide, three screens.
    for (name, item, index) in [("grace1", song, 0), ("grace2", song, 1), ("psalm", psalm, 0), ("john", john, 0)] {
        state.fusion.selectSlide(item: item, slideIndex: index)
        try save("show-\(name)-projector", width: 1600, height: 900) { SlideRendererView(fusion: state.fusion, destination: .projector) }
        try save("show-\(name)-stream", width: 1280, height: 720) {
            ZStack {
                MotionBackgroundView(pattern: .sunriseCross, animated: false)
                BroadcastLowerThirdView(fusion: state.fusion)
            }
        }
        try renderSnapshot("website-\(name)-stage", width: 1280, height: 720) { StageDisplayView(appState: state) }
    }

    // The app itself, in Black.
    let before = AppTheme.current
    defer { AppTheme.apply(before) }
    AppTheme.apply(.dark)
    state.fusion.selectSlide(item: song, slideIndex: 0)
    state.fusion.cueSlide(item: psalm, slideIndex: 0)
    for (name, tab) in [("presentation", StudioTab.presentation), ("switcher", .switcher)] {
        state.activeStudioTab = tab.rawValue
        try renderSnapshot("website-\(name)", titled: true) { MainStudioView(appState: state) }
    }
    // The signs that show what's on.
    let routing = OutputRoutingManager.shared
    routing.fohOutput = .showing("Projector")
    state.fusion.isBlackout = true
    state.activeStudioTab = StudioTab.presentation.rawValue
    try renderSnapshot("website-signs", titled: true) { MainStudioView(appState: state) }
    state.fusion.isBlackout = false
    routing.fohOutput = .off

    let snapshots = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-snapshots")
    func snapshot(_ name: String) throws -> CGImage {
        let data = try Data(contentsOf: snapshots.appendingPathComponent("snap-website-\(name).png"))
        return try #require(NSBitmapImageRep(data: data)?.cgImage)
    }
    try write(snapshot("presentation"), "app-presentation")
    try write(snapshot("switcher"), "app-switcher")
    let signs = try snapshot("signs")
    try write(try #require(signs.cropping(to: CGRect(x: 1826, y: 0, width: 1054, height: 200))), "app-signs")
    for name in ["grace1", "grace2", "psalm", "john"] {
        // Only what the stage sees, without the operator's controls around it.
        let full = try snapshot("\(name)-stage"), w = CGFloat(full.width)
        let stage = CGRect(x: w * 0.0475, y: w * 0.0085, width: w * 0.905, height: w * 0.5075)
        try write(try #require(full.cropping(to: stage)), "show-\(name)-stage")
    }
}
