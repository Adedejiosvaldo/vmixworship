import Testing
import Foundation
import CoreImage
import SwiftUI
import AVFoundation
@testable import AetherCast

@Suite("AetherCast Engine Unit Tests")
struct AetherCastTests {
    
    // MARK: - Scripture Engine & Bible Parser Tests
    
    @Test("Bible Parser parses standard references accurately")
    func testScriptureParsing() {
        let engine = BibleEngine.shared
        
        // Test single verse: John 3:16
        let q1 = engine.parseReference("John 3:16")
        #expect(q1 != nil)
        #expect(q1?.book == "John")
        #expect(q1?.chapter == 3)
        #expect(q1?.startVerse == 16)
        #expect(q1?.endVerse == 16)
        
        let verses1 = engine.fetchVerses(query: q1!)
        #expect(!verses1.isEmpty)
        #expect(verses1.first?.text.contains("For God so loved the world") == true)
        
        // Test verse range: Romans 8:28-31
        let q2 = engine.parseReference("Rom 8:28-31")
        #expect(q2 != nil)
        #expect(q2?.book == "Romans")
        #expect(q2?.chapter == 8)
        #expect(q2?.startVerse == 28)
        #expect(q2?.endVerse == 31)
        
        // Test chapter-only reference: Psalm 23
        let q3 = engine.parseReference("Psalm 23")
        #expect(q3 != nil)
        #expect(q3?.book == "Psalms")
        #expect(q3?.chapter == 23)
        
        let verses3 = engine.fetchVerses(query: q3!)
        #expect(verses3.count == 6)
        #expect(verses3.first?.text == "The LORD is my shepherd; I shall not want.")
    }
    
    @Test("High-Speed Scripture Stepper shortcuts: gen auto-resolves to Genesis and spacebar parses chapter and verse")
    func testHighSpeedScriptureStepper() {
        let engine = BibleEngine.shared
        
        // 1. Prefix and alias resolution
        #expect(engine.resolveCanonicalBook("gen") == "Genesis")
        #expect(engine.resolveCanonicalBook("ge") == "Genesis")
        #expect(engine.resolveCanonicalBook("gene") == "Genesis")
        #expect(engine.resolveCanonicalBook("exo") == "Exodus")
        #expect(engine.resolveCanonicalBook("ex") == "Exodus")
        #expect(engine.resolveCanonicalBook("ps") == "Psalms")
        #expect(engine.resolveCanonicalBook("psa") == "Psalms")
        #expect(engine.resolveCanonicalBook("rom") == "Romans")
        #expect(engine.resolveCanonicalBook("mat") == "Matthew")
        #expect(engine.resolveCanonicalBook("1cor") == "1 Corinthians")
        #expect(engine.resolveCanonicalBook("rev") == "Revelation")
        
        // 2. Space-separated query matching "gen 9 1"
        let q1 = engine.parseReference("gen 9 1")
        #expect(q1 != nil)
        #expect(q1?.book == "Genesis")
        #expect(q1?.chapter == 9)
        #expect(q1?.startVerse == 1)
        #expect(q1?.endVerse == 1)
        
        let verses1 = engine.fetchVerses(query: q1!)
        #expect(!verses1.isEmpty)
        #expect(verses1.first?.book == "Genesis")
        #expect(verses1.first?.chapter == 9)
        #expect(verses1.first?.verse == 1)
        #expect(verses1.first?.text.contains("God blessed Noah") == true)
        
        // 3. Multi-verse space syntax: "gen 9 1-5"
        let q2 = engine.parseReference("gen 9 1-5")
        #expect(q2 != nil)
        #expect(q2?.book == "Genesis")
        #expect(q2?.chapter == 9)
        #expect(q2?.startVerse == 1)
        #expect(q2?.endVerse == 5)
        
        let verses2 = engine.fetchVerses(query: q2!)
        #expect(verses2.count == 5)
        
        // 4. "gen 9:1" colon syntax
        let q3 = engine.parseReference("gen 9:1")
        #expect(q3 != nil)
        #expect(q3?.book == "Genesis")
        #expect(q3?.chapter == 9)
        #expect(q3?.startVerse == 1)
    }
    
    @Test("Bible Engine supports multiple translations (KJV, ASV, WEB)")
    func testBibleTranslations() {
        let engine = BibleEngine.shared
        
        let kjvQuery = ScriptureQuery(book: "John", chapter: 3, startVerse: 16, translation: .kjv)
        let asvQuery = ScriptureQuery(book: "John", chapter: 3, startVerse: 16, translation: .asv)
        let bbeQuery = ScriptureQuery(book: "John", chapter: 3, startVerse: 16, translation: .bbe)
        let webQuery = ScriptureQuery(book: "John", chapter: 3, startVerse: 16, translation: .web)
        
        let kjvVerses = engine.fetchVerses(query: kjvQuery)
        let asvVerses = engine.fetchVerses(query: asvQuery)
        let bbeVerses = engine.fetchVerses(query: bbeQuery)
        let webVerses = engine.fetchVerses(query: webQuery)
        
        #expect(!kjvVerses.isEmpty)
        #expect(!asvVerses.isEmpty)
        #expect(!bbeVerses.isEmpty)
        #expect(!webVerses.isEmpty)
        
        #expect(kjvVerses.first?.translation == .kjv)
        #expect(asvVerses.first?.translation == .asv)
        #expect(bbeVerses.first?.translation == .bbe)
        #expect(webVerses.first?.translation == .web)
    }
    
    @Test("Complete Bible Database covers Old and New Testaments from Genesis to Revelation")
    func testCompleteBibleCoverage() {
        let engine = BibleEngine.shared
        
        // Genesis 1:1
        let gen = engine.fetchVerses(query: ScriptureQuery(book: "Genesis", chapter: 1, startVerse: 1))
        #expect(gen.first?.text.contains("heaven and the earth") == true)
        
        // Exodus 20:3 (Ten Commandments)
        let exo = engine.fetchVerses(query: ScriptureQuery(book: "Exodus", chapter: 20, startVerse: 3))
        #expect(exo.first?.text.contains("gods before me") == true)
        
        // Matthew 6:9 (Lord's Prayer)
        let mat = engine.fetchVerses(query: ScriptureQuery(book: "Matthew", chapter: 6, startVerse: 9))
        #expect(mat.first?.text.contains("Our Father which art in heaven") == true)
        
        // Revelation 22:21 (Final verse of the Bible)
        let rev = engine.fetchVerses(query: ScriptureQuery(book: "Revelation", chapter: 22, startVerse: 21))
        #expect(!rev.isEmpty)
        #expect(rev.first?.text.contains("grace of our Lord") == true)
        
        // Full concordance search test
        let searchResults = engine.searchScriptures(text: "faith hope charity", translation: .kjv)
        #expect(!searchResults.isEmpty)
        #expect(searchResults.contains { $0.book == "1 Corinthians" && $0.chapter == 13 })
        // Either apostrophe works in every translation, commas don't matter, and % isn't a wildcard.
        for (words, translation) in [("LORD's", BibleTranslation.kjv), ("LORD’s", .kjv), ("God's", .ylt), ("God’s", .ylt), ("faith, hope,", .kjv)] {
            let found = engine.searchScriptures(text: words, translation: translation)
            let first = words.replacingOccurrences(of: "’", with: "'").components(separatedBy: ",")[0].lowercased()
            #expect(!found.isEmpty, "\(words)")
            #expect(found.allSatisfy { $0.text.replacingOccurrences(of: "’", with: "'").lowercased().contains(first) }, "\(words)")
        }
        #expect(engine.searchScriptures(text: "%", translation: .kjv).isEmpty)
        
        // 66 Books verification
        #expect(engine.books.count == 66)
    }

    @Test("Songs are found by any of their words, in any order")
    func songSearch() {
        let songs = SongLibrary.shared.defaultSongs
        #expect(SongSearch.find("peace like a river", in: songs).first?.title == "It Is Well with My Soul")
        #expect(SongSearch.find("soul well", in: songs).first?.title == "It Is Well with My Soul")
        #expect(SongSearch.find("Heavens joys", in: songs) == SongSearch.find("heaven’s joys", in: songs))
        #expect(!SongSearch.find("Heavens joys", in: songs).isEmpty)
        #expect(SongSearch.find("zzzz", in: songs).isEmpty)
        #expect(SongSearch.find(" ", in: songs).count == songs.count)
    }
    
    // MARK: - Song Library Tests
    
    @Test("Song Library contains preloaded worship songs with valid sections")
    func testSongLibrary() {
        let lib = SongLibrary.shared
        #expect(lib.defaultSongs.count >= 5)
        
        let itIsWell = lib.defaultSongs.first { $0.title == "It Is Well with My Soul" }
        #expect(itIsWell != nil)
        #expect(itIsWell?.sections.count ?? 0 >= 4)
        
        let hasChorus = itIsWell?.sections.contains { $0.type == .chorus } ?? false
        #expect(hasChorus)
    }
    
    // MARK: - Fusion Engine (Intertwined Bridge) Tests
    
    @Test("Fusion Engine builds default service schedule and arms lower thirds")
    @MainActor
    func testFusionEngine() {
        // Schedules come from setup files: a new engine starts empty
        let fusion = FusionEngine()
        #expect(fusion.schedule.isEmpty)
        
        // The Sunday template builds a sample service on request
        fusion.buildDefaultSchedule()
        #expect(fusion.schedule.count >= 3)
        
        // Select first song item
        let songItem = fusion.schedule[1]
        #expect(songItem.type == .song)
        fusion.selectSlide(item: songItem, slideIndex: 0)
        
        #expect(fusion.activeSlide != nil)
        #expect(!fusion.lowerThirdTitle.isEmpty)
        #expect(!fusion.lowerThirdBadge.isEmpty)
        
        // Advance slide
        let initialSlideId = fusion.activeSlide?.id
        fusion.nextSlide()
        #expect(fusion.activeSlide?.id != initialSlideId)
        
        // Test Clear Text and Blackout
        fusion.isTextCleared = true
        #expect(fusion.isTextCleared)
        fusion.isBlackout = true
        #expect(fusion.isBlackout)
    }
    
    @Test("Schedules round-trip through setup files; older files without one open empty")
    @MainActor
    func testSchedulePersistence() throws {
        let item = ScheduleItem(
            title: "Announcements", subtitle: "", type: .media,
            slides: [PresentationSlide(title: "Slide 1", bodyText: "Welcome",
                                       background: .color("#112233"),
                                       textStyle: SlideTextStyle(fontName: "Helvetica", sizeScale: 1.2, isBold: false))]
        )
        let data = try JSONEncoder().encode(StudioPreset(name: "With Schedule", schedule: [item]))
        let decoded = try JSONDecoder().decode(StudioPreset.self, from: data)
        #expect(decoded.schedule == [item])
        
        // A file saved before schedules were stored has no "schedule" key
        var json = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        json.removeValue(forKey: "schedule")
        let legacy = try JSONDecoder().decode(StudioPreset.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(legacy.schedule == nil)
        
        let fusion = FusionEngine()
        fusion.loadSchedule(legacy.schedule ?? [])
        #expect(fusion.schedule.isEmpty)
    }
    
    @Test("Compositor places program, fades to preview, and draws overlays")
    func testCompositor() {
        let engine = CompositorEngine(size: CGSize(width: 64, height: 36), fps: 30)
        func solid(_ r: Double, _ g: Double, _ b: Double) -> CompositorSource {
            let source = FrameSource()
            let ctx = CIContext()
            let img = CIImage(color: CIColor(red: r, green: g, blue: b)).cropped(to: CGRect(x: 0, y: 0, width: 32, height: 18))
            source.update(ctx.createCGImage(img, from: img.extent)!)
            var s = CompositorSource(provider: source)
            s.fill = true
            return s
        }
        var state = CompositorState()
        state.program = solid(1, 0, 0)
        
        // Program fills the frame
        let red = engine.pixel(of: engine.compose(state), x: 32, y: 18)
        #expect(red[0] > 240 && red[2] < 15)
        
        // Halfway through a fade the frame is a mix of program and preview
        state.preview = solid(0, 0, 1)
        state.tBar = 0.5
        state.transition = .fade
        let mix = engine.pixel(of: engine.compose(state), x: 32, y: 18)
        #expect(mix[0] > 60 && mix[2] > 60)
        
        // Picture-in-picture sits in the top-right corner (CI origin is bottom-left)
        state.preview = nil
        state.pip = solid(0, 1, 0)
        let corner = engine.pixel(of: engine.compose(state), x: 56, y: 32)
        #expect(corner[1] > 240)
        let middle = engine.pixel(of: engine.compose(state), x: 10, y: 5)
        #expect(middle[0] > 240)
        
        // Fade to black wins over everything
        state.isFTB = true
        let black = engine.pixel(of: engine.compose(state), x: 32, y: 18)
        #expect(black[0] < 5 && black[1] < 5 && black[2] < 5)
    }
    
    @Test("Importing a PDF makes one full-screen slide per page")
    func testPDFImport() async throws {
        // Build a 3-page PDF
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-test-\(UUID()).pdf")
        var box = CGRect(x: 0, y: 0, width: 1024, height: 576)
        let ctx = CGContext(url as CFURL, mediaBox: &box, nil)!
        for _ in 0..<3 { ctx.beginPDFPage(nil); ctx.setFillColor(red: 0, green: 0, blue: 1, alpha: 1); ctx.fill(box); ctx.endPDFPage() }
        ctx.closePDF()
        
        let item = try await SlideImporter.importDeck(url)
        #expect(item.slides.count == 3)
        #expect(item.type == .sermon)
        // Imported pages need no text and are stored as files
        #expect(item.slides.allSatisfy { $0.hasContent })
        if case .document(let page) = item.slides[0].background {
            #expect(FileManager.default.fileExists(atPath: page.path))
            try? FileManager.default.removeItem(at: page.deletingLastPathComponent())
        } else {
            Issue.record("expected a document background")
        }
    }
    
    @Test("Countdown slides count as content and old slides decode without new fields")
    func testCountdownAndCompatibility() throws {
        let countdown = PresentationSlide(title: "Countdown", bodyText: "", countdownSeconds: 300)
        #expect(countdown.hasContent)
        #expect(!PresentationSlide(title: "Blank", bodyText: "  ").hasContent)
        
        let legacy = #"{"id":"\#(UUID().uuidString)","title":"V1","bodyText":"Amazing grace"}"#
        let decoded = try JSONDecoder().decode(PresentationSlide.self, from: Data(legacy.utf8))
        #expect(decoded.countdownSeconds == nil && decoded.background == nil)
    }
    
    @Test("Graphics save with the setup but always load off air")
    @MainActor
    func testGraphicsPersistence() throws {
        var strap = Graphic.newLowerThird()
        strap.isOnAir = true
        let data = try JSONEncoder().encode(StudioPreset(name: "G", graphics: [strap]))
        let loaded = try JSONDecoder().decode(StudioPreset.self, from: data)
        #expect(loaded.graphics?.count == 1)
        #expect(loaded.graphics?.first?.isOnAir == false)
        #expect(loaded.graphics?.first?.position == .bottomLeft)
        
        // Clear (Esc) takes graphics off air too
        let state = AppState.shared
        state.graphics = [strap]
        state.clearAllOverlays()
        #expect(state.graphics.allSatisfy { !$0.isOnAir })
        state.graphics = []
    }
    
    @Test("Take follows the verse mode; flyers always go full screen and can loop")
    @MainActor
    func testTakeAndFlyerLoop() async throws {
        let state = AppState.shared
        state.newSetup()
        let verses = BibleEngine.shared.fetchVerses(query: ScriptureQuery(book: "John", chapter: 3, startVerse: 16, endVerse: 17))
        
        // Lower-third mode: verse goes over Program, slides input not forced on
        UserDefaults.standard.set(ScriptureSendMode.lowerThird.rawValue, forKey: "scriptureSendMode")
        state.projectScripturePreview(verses)
        state.takeCued()
        #expect(state.isLowerThirdOnAir)
        #expect(state.fusion.activeItem?.type == .scripture)
        
        // Full-screen mode: lower third off, slides input on Program
        UserDefaults.standard.set(ScriptureSendMode.fullScreen.rawValue, forKey: "scriptureSendMode")
        state.projectScripturePreview(verses)
        state.takeCued()
        #expect(!state.isLowerThirdOnAir)
        #expect(state.programInput?.type == .presentation)
        
        state.newSetup()
        
        // Looping uses its own engine: other tests share AppState and would change what's live
        // during the wait (which correctly stops a loop).
        let fusion = FusionEngine()
        let flyers = ScheduleItem(id: FlyerStore.itemID, title: "Flyers", subtitle: "", type: .media, slides: [
            PresentationSlide(title: "A", bodyText: "A"), PresentationSlide(title: "B", bodyText: "B")
        ])
        fusion.cueSlide(item: flyers, slideIndex: 1)
        fusion.goLive()
        fusion.loopSeconds = 1
        // A looping item wraps from the last slide back to the first. Wait for it rather than
        // sleeping a fixed time: other tests can hold the main actor (snapshot rendering) and
        // delay the 1-second tick, which is starvation, not a loop bug.
        let deadline = Date().addingTimeInterval(60)
        while fusion.activeItem?.activeSlideIndex != 0 && Date() < deadline {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        #expect(fusion.activeItem?.activeSlideIndex == 0)
        
        // Taking something else live stops the loop
        fusion.presentQuickScripture(verses: verses)
        #expect(fusion.loopSeconds == nil)
    }
    
    @Test("Multi-verse scripture passage builds paginated slides and arms lower third")
    @MainActor
    func testMultiVersePassageProjection() {
        let engine = BibleEngine.shared
        let fusion = FusionEngine.shared
        
        let verses = engine.fetchVerses(query: ScriptureQuery(book: "Psalms", chapter: 23, startVerse: 1, endVerse: 6))
        #expect(verses.count == 6)
        
        fusion.presentQuickScripture(verses: verses)
        #expect(fusion.activeItem != nil)
        #expect(fusion.activeItem?.slides.count == 6)
        #expect(fusion.activeSlide?.title == "Psalms 23:1")
        #expect(fusion.lowerThirdTitle.contains("The LORD is my shepherd"))
        
        // Advance to next verse (Psalms 23:2)
        fusion.nextSlide()
        #expect(fusion.activeSlide?.title == "Psalms 23:2")
        #expect(fusion.lowerThirdTitle.contains("green pastures"))
    }
    
    // MARK: - Switcher Bus & Transitions Tests
    
    @Test("Switcher Bus Cut and Tally states execute properly")
    @MainActor
    func testSwitcherBus() {
        let state = AppState.shared
        
        let initialPGM = state.programInputIndex
        let initialPRV = state.previewInputIndex
        
        // Execute Cut
        state.performCut()
        
        #expect(state.programInputIndex == initialPRV)
        #expect(state.previewInputIndex == initialPGM)
        
        // Verify all overlays are inactive by default
        state.clearAllOverlays()
        #expect(state.overlays.allSatisfy { !$0.isActive })
        
        // Overlays are independent: the lower third and picture-in-picture can be on air together
        #expect(state.overlays.map(\.placement) == [.lowerThird, .pictureInPicture])
        state.toggleOverlay(1)
        state.toggleOverlay(2)
        #expect(state.overlays.allSatisfy { $0.isActive })
        
        // Toggling one off leaves the other on
        state.toggleOverlay(2)
        #expect(state.overlays[0].isActive == true)
        #expect(state.overlays[1].isActive == false)
        
        state.clearAllOverlays()
        #expect(state.overlays.allSatisfy { !$0.isActive })
        
        // Test double-click setting
        state.doubleClickSendsToLive = true
        #expect(state.doubleClickSendsToLive == true)
    }
    
    @Test("Removing the live input falls Program back to the cued preview, and ⌘Z restores it")
    @MainActor
    func testRemoveInputFallbackAndUndo() {
        let state = AppState.shared
        let savedInputs = state.inputs
        let savedProgram = state.programInputIndex
        let savedPreview = state.previewInputIndex
        defer {
            state.inputs = savedInputs
            state.programInputIndex = savedProgram
            state.previewInputIndex = savedPreview
        }
        
        state.inputs = [
            VideoInput(channelIndex: 1, name: "Cam A", type: .colorBars),
            VideoInput(channelIndex: 2, name: "Cam B", type: .colorBars),
            VideoInput(channelIndex: 3, name: "Cam C", type: .colorBars)
        ]
        state.programInputIndex = 2 // Cam B is live
        state.previewInputIndex = 3 // Cam C is cued
        
        state.removeInput(id: state.inputs[1].id) // remove the ON AIR input
        
        #expect(state.inputs.count == 2)
        #expect(state.programInput?.name == "Cam C") // Program handed off to the cued preview
        #expect(state.previewInput?.name == "Cam C") // Preview kept its surviving input
        for (idx, input) in state.inputs.enumerated() {
            #expect(input.channelIndex == idx + 1)
        }
        #expect(state.lastRemovedInput != nil)
        
        // ⌘Z puts the on-air input back on air, exactly where it was
        state.undoLastRemoval()
        #expect(state.inputs.count == 3)
        #expect(state.programInput?.name == "Cam B")
        #expect(state.previewInput?.name == "Cam C")
        #expect(state.lastRemovedInput == nil)
        
        // Off-air removals never move the buses
        state.removeInput(id: state.inputs[0].id) // Cam A, neither live nor cued
        #expect(state.programInput?.name == "Cam B")
        #expect(state.previewInput?.name == "Cam C")
    }
    
    @Test("Back to Camera returns the stream to the last camera and drops the lower third")
    @MainActor
    func testBackToCamera() {
        let state = AppState.shared
        let saved = (state.inputs, state.programInputIndex, state.previewInputIndex, state.overlays)
        defer {
            state.inputs = saved.0; state.programInputIndex = saved.1
            state.previewInputIndex = saved.2; state.overlays = saved.3
        }
        state.inputs = [
            VideoInput(channelIndex: 1, name: "Pulpit", type: .colorBars),
            VideoInput(channelIndex: 2, name: "Slides", type: .presentation)
        ]
        state.programInputIndex = 1
        state.previewInputIndex = 1
        state.showSlidesOnProgram()
        #expect(state.programInput?.type == .presentation)
        #expect(state.isStreamShowingPresentation)

        state.backToCamera()
        #expect(state.programInput?.name == "Pulpit")
        #expect(!state.isLowerThirdOnAir)
    }

    @Test("Tests never write to the operator's real files")
    @MainActor
    func testStorageIsIsolated() {
        let real = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].path
        #expect(AppStorageLocation.isRunningTests)
        #expect(!AppStorageLocation.directory.path.hasPrefix(real))
        #expect(!ProjectPersistenceManager.shared.autoSaveURL.path.hasPrefix(real))
    }

    @Test("Changing Program during Auto stops Auto, so it never cuts a second time")
    @MainActor
    func testProgramChangeCancelsAuto() async throws {
        let state = AppState()
        state.inputs = (1...3).map { VideoInput(channelIndex: $0, name: "Cam \($0)", type: .colorBars) }

        // Cut during Auto
        state.programInputIndex = 1
        state.previewInputIndex = 2
        state.transition.durationMs = 150
        state.performAutoTransition()
        #expect(state.transition.isAutoRunning)
        state.performCut()
        #expect(state.programInputIndex == 2)
        #expect(!state.transition.isAutoRunning)
        try await Task.sleep(nanoseconds: 600_000_000)
        #expect(state.programInputIndex == 2)
        #expect(state.tBarPosition == 0)

        // Any other route to Program during Auto
        state.performAutoTransition()
        state.selectProgramInput(3)
        #expect(!state.transition.isAutoRunning)
        try await Task.sleep(nanoseconds: 600_000_000)
        #expect(state.programInputIndex == 3)

        // Left alone, Auto still finishes
        state.previewInputIndex = 1
        state.performAutoTransition()
        let deadline = Date().addingTimeInterval(60)
        while state.transition.isAutoRunning && Date() < deadline {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        #expect(state.programInputIndex == 1)
        #expect(state.previewInputIndex == 3)
    }

    @Test("Taking an input live moves the old one to Preview; choosing PiP does not air it")
    @MainActor
    func testTakeInputLiveAndAssignPiP() {
        let state = AppState()
        state.inputs = (1...3).map { VideoInput(channelIndex: $0, name: "Cam \($0)", type: .colorBars) }
        state.programInputIndex = 1
        state.previewInputIndex = 2

        // A double-click previews on the first click, then takes it live.
        state.selectPreviewInput(3)
        state.takeInputLive(3)
        #expect(state.programInputIndex == 3)
        #expect(state.previewInputIndex == 1)
        state.takeInputLive(3)   // already live: nothing moves
        #expect(state.programInputIndex == 3)
        #expect(state.previewInputIndex == 1)

        state.assignPictureInPicture(inputId: state.inputs[1].id)
        #expect(!state.isPictureInPicture(state.inputs[1].id))
        state.togglePictureInPicture(inputId: state.inputs[1].id)
        #expect(state.isPictureInPicture(state.inputs[1].id))
        state.assignPictureInPicture(inputId: nil)
        #expect(!state.overlays.contains { $0.placement == .pictureInPicture && $0.isActive })
    }

    @Test("The app theme never changes what goes out: a name strap looks the same in every theme")
    @MainActor
    func testThemeDoesNotReachOutput() throws {
        let saved = AppTheme.current
        defer { AppTheme.apply(saved) }
        var renders: [[UInt8]] = []
        for theme in AppTheme.allCases {
            AppTheme.apply(theme)
            let renderer = ImageRenderer(content: GraphicView(graphic: .newLowerThird(), frame: CGSize(width: 1280, height: 720))
                .environment(\.colorScheme, theme.colorScheme))
            let image = try #require(renderer.cgImage)
            var pixels = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = try #require(CGContext(
                data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
                bytesPerRow: image.width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            renders.append(pixels)
        }
        // Even one theme drawn twice can differ by 1/255 (renderer rounding), so allow 2.
        for other in renders.dropFirst() {
            #expect(other.count == renders[0].count)
            let largest = zip(other, renders[0]).map { abs(Int($0) - Int($1)) }.max() ?? 0
            #expect(largest <= 2)
        }
    }

    @Test("Adding inputs: unique names, a useful Preview, and Preview left alone after that")
    @MainActor
    func testAddingInputs() {
        let state = AppState()
        state.newSetup()
        for _ in 1...3 {
            state.addInput(VideoInput(channelIndex: 0, name: state.uniqueInputName("Slides"), type: .colorBars), preservePreview: true)
        }
        #expect(state.inputs.map(\.name) == ["Slides", "Slides 2", "Slides 3"])
        #expect(state.inputs.map(\.channelIndex) == [1, 2, 3])
        #expect(state.programInputIndex == 1)
        #expect(state.previewInputIndex == 2)
    }

    @Test("Web links: accepts real addresses, fixes a missing https, rejects the rest")
    func testWebInputLink() {
        #expect(WebInputLink.normalized(" https://youtu.be/abc ") == "https://youtu.be/abc")
        #expect(WebInputLink.normalized("youtube.com/watch?v=abc") == "https://youtube.com/watch?v=abc")
        #expect(WebInputLink.normalized("") == nil)
        #expect(WebInputLink.normalized("hello") == nil)
        #expect(WebInputLink.normalized("amazing grace video") == nil)
        #expect(WebInputLink.normalized("file:///etc/hosts") == nil)
        #expect(WebInputLink.normalized("javascript:alert(1)") == nil)
    }

    @Test("Web and Black inputs go out as pure black, never a yellow placeholder")
    @MainActor
    func testWebAndBlackOutput() throws {
        for type in [InputType.webUrl, .solidColor] {
            let input = VideoInput(channelIndex: 1, name: "Out", type: type, webURLString: "about:blank")
            let renderer = ImageRenderer(content: InputRendererView(input: input, appState: .shared, isProgramBus: true)
                .frame(width: 320, height: 180)
                .environment(\.isOffscreenRender, true))
            let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
            for (x, y) in [(5, 5), (160, 90), (300, 170)] {
                let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                #expect(max(color.redComponent, color.greenComponent, color.blueComponent) < 0.01)
            }
        }
    }

    @Test("A muted video stays muted when it goes live, and Solo can't silence the output")
    @MainActor
    func testMuteSurvivesSwitching() {
        let audio = AudioMixerEngine()
        let video = UUID(), other = UUID()
        audio.channels = [
            AudioChannel(source: .videoInput(video), name: "Video", sourceName: "", audioFollowVideo: true),
            AudioChannel(source: .device("mic"), name: "Mic", sourceName: "", isSolo: false),
            AudioChannel(source: .device("mic2"), name: "Mic 2", sourceName: "", isSolo: true)
        ]
        audio.handleAudioFollowVideo(programInputID: other)
        #expect(audio.channels.map(audio.isAudible) == [false, true, true])
        #expect(!audio.channels[0].isMuted) // closed by the picture, not by a mute
        audio.handleAudioFollowVideo(programInputID: video)
        #expect(audio.isAudible(audio.channels[0]))

        audio.channels[0].isMuted = true
        audio.handleAudioFollowVideo(programInputID: other)
        audio.handleAudioFollowVideo(programInputID: video)
        #expect(audio.channels[0].isMuted)
        #expect(!audio.isAudible(audio.channels[0]))
    }

    @Test("A video is in the mixer as soon as it is added, and gone as soon as it is removed")
    @MainActor
    func testVideoChannelIsImmediate() {
        let state = AppState()
        state.newSetup()
        let video = VideoInput(channelIndex: 1, name: "Welcome", type: .videoFile)
        state.addInput(video)
        #expect(state.audio.channels.contains { $0.source == .videoInput(video.id) && $0.audioFollowVideo })
        state.inputs[0].name = "Sermon Intro"
        #expect(state.audio.channels.first { $0.source == .videoInput(video.id) }?.name == "Sermon Intro")
        state.removeInput(id: video.id)
        #expect(!state.audio.channels.contains { $0.source == .videoInput(video.id) })
    }

    @Test("On-air videos: Program, the incoming side of a transition, and active PiP only")
    @MainActor
    func testOnAirVideoIDs() {
        let state = AppState()
        state.newSetup()
        state.inputs = (1...3).map { VideoInput(channelIndex: $0, name: "V\($0)", type: .videoFile) }
            + [VideoInput(channelIndex: 4, name: "Cam", type: .colorBars)]
        let ids = state.inputs.map(\.id)
        state.programInputIndex = 1
        state.previewInputIndex = 2
        #expect(state.onAirVideoIDs == [ids[0]])
        state.tBarPosition = 0.4
        #expect(state.onAirVideoIDs == [ids[0], ids[1]])
        state.performCut()
        #expect(state.onAirVideoIDs == [ids[1]])
        state.assignPictureInPicture(inputId: ids[2])
        #expect(state.onAirVideoIDs == [ids[1]])
        state.togglePictureInPicture(inputId: ids[2])
        #expect(state.onAirVideoIDs == [ids[1], ids[2]])
        state.programInputIndex = 4
        #expect(state.onAirVideoIDs == [ids[2]])
    }

    @Test("Nothing can change the incoming picture during a transition, by hand or on Auto")
    @MainActor
    func testPreviewIsLockedDuringTransition() async throws {
        let state = AppState()
        state.newSetup()
        for n in 1...4 { state.addInput(VideoInput(channelIndex: n, name: "C\(n)", type: .colorBars), preservePreview: true) }
        state.selectProgramInput(1)
        state.selectPreviewInput(2)
        let live = state.inputs[0].id, incoming = state.inputs[1].id, third = state.inputs[2].id

        func attemptEverything() {
            state.selectPreviewInput(3)
            state.moveInput(id: third, to: live)
            state.removeInput(id: incoming)
            state.removeInput(id: live)
            state.removeInput(id: third)
            state.addInput(VideoInput(channelIndex: 0, name: "Late", type: .colorBars))
            #expect(state.programInput?.id == live)
            #expect(state.previewInput?.id == incoming)
            #expect(state.isTransitioning)
        }

        // By hand
        state.tBarPosition = 0.4
        attemptEverything()
        #expect(state.tBarPosition == 0.4)
        #expect(state.operatorNotice?.message.contains("Finish the transition") == true)
        state.tBarPosition = 0
        state.selectPreviewInput(3) // free again
        #expect(state.previewInput?.id == third)
        state.selectPreviewInput(2)

        // On Auto, from its very first moment
        state.transition.durationMs = 200
        state.performAutoTransition()
        attemptEverything()
        let deadline = Date().addingTimeInterval(60)
        while state.isTransitioning && Date() < deadline { try await Task.sleep(nanoseconds: 20_000_000) }
        #expect(state.programInput?.id == incoming)
        #expect(state.previewInput?.id == live)

        // Cut and taking an input live still work mid-transition.
        state.tBarPosition = 0.5
        state.takeInputLive(3)
        #expect(state.programInput?.id == third)
        #expect(state.previewInput?.id == incoming)
        #expect(!state.isTransitioning)
        state.tBarPosition = 0.5
        state.performCut()
        #expect(state.programInput?.id == incoming)
    }

    @Test("Auto finishes a half-pulled fader without jumping back")
    @MainActor
    func testAutoContinuesFromFader() async throws {
        let state = AppState()
        state.newSetup()
        state.inputs = (1...2).map { VideoInput(channelIndex: $0, name: "C\($0)", type: .colorBars) }
        state.programInputIndex = 2
        state.previewInputIndex = 1
        state.transition.durationMs = 150
        let deadline = Date().addingTimeInterval(60) // generous: other tests draw on the main thread
        state.tBarPosition = 0.5
        state.performAutoTransition()                     // finishes from there, never backwards
        var lowest = 1.0
        while state.transition.isAutoRunning && Date() < deadline {
            lowest = min(lowest, state.tBarPosition)
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        #expect(lowest >= 0.5)
        #expect(state.programInputIndex == 1)
    }

    @Test("A real video waits on frame one, plays on air, rewinds off air, and can stop at its end")
    @MainActor
    func testVideoPlaybackFollowsAir() async throws {
        // One second of solid green at 10 fps
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("aethercast-\(UUID()).mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let track = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 320, AVVideoHeightKey: 180])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: track, sourcePixelBufferAttributes: nil)
        writer.add(track)
        #expect(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<10 {
            while !track.isReadyForMoreMediaData { try await Task.sleep(nanoseconds: 5_000_000) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, 320, 180, kCVPixelFormatType_32BGRA, nil, &buffer)
            let pixels = try #require(buffer)
            CVPixelBufferLockBaseAddress(pixels, [])
            let bytes = CVPixelBufferGetBaseAddress(pixels)!.assumingMemoryBound(to: UInt8.self)
            for i in 0..<(CVPixelBufferGetBytesPerRow(pixels) * 180) { bytes[i] = i % 4 == 1 || i % 4 == 3 ? 255 : 0 }
            CVPixelBufferUnlockBaseAddress(pixels, [])
            #expect(adaptor.append(pixels, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 10)))
        }
        track.markAsFinished()
        writer.endSession(atSourceTime: CMTime(value: 10, timescale: 10))
        await writer.finishWriting()
        #expect(writer.status == .completed)

        func wait(_ what: Comment, until done: () -> Bool) async throws {
            // One reading decides: asking again after it passes could see a later moment.
            let deadline = Date().addingTimeInterval(60)
            var passed = done()
            while !passed && Date() < deadline {
                try await Task.sleep(nanoseconds: 20_000_000)
                passed = done()
            }
            #expect(passed, what)
        }

        let engine = VideoPlayerEngine()
        let id = UUID()
        _ = engine.player(for: id, url: url)
        try await wait("loads") { engine.status(for: id).duration > 0.9 }
        // Off air: not playing, but its first frame can already be sent out.
        try await wait("paused first frame is available to the stream") { engine.currentFrame(for: id, url: url) != nil }
        #expect(!engine.status(for: id).isPlaying)
        #expect(engine.status(for: id).time == 0)

        engine.setOnAir([id])
        try await wait("plays on air") { engine.status(for: id).time > 0.1 }
        engine.setOnAir([])
        #expect(!engine.status(for: id).isPlaying)
        try await wait("rewinds off air") { engine.status(for: id).time == 0 }

        // A cued position is respected when it goes on air.
        engine.seek(id, to: 0.6)
        try await wait("cues") { abs(engine.status(for: id).time - 0.6) < 0.05 }
        engine.setNonLooping([id])
        engine.setOnAir([id])
        try await wait("stops at its end when repeat is off") {
            !engine.status(for: id).isPlaying && engine.status(for: id).remaining < 0.15
        }
        // Repeat on: it goes round and keeps playing.
        engine.setNonLooping([])
        engine.playFromStart(id, url: url)
        // Seeking is asynchronous: until it lands, the player still reports the old end position.
        try await wait("goes back to the start") { engine.status(for: id).time < 0.3 }
        try await wait("gets near the end") { engine.status(for: id).time > 0.7 }
        try await wait("repeats") { engine.status(for: id).time < 0.5 && engine.status(for: id).isPlaying }
        engine.setOnAir([])
    }

    @Test("Composer: blank line splits slides, [Label] and section names name them, round-trips")
    func testComposer() {
        let text = "Verse 1\nAmazing grace\nhow sweet\n\n[Chorus]\nIt is well\n\nBridge:\n\nThe earth shall soon\n\nplain block"
        let parts = ScheduleItem.composedSections(from: text, prefix: "Slide")
        #expect(parts.map(\.label) == ["Verse 1", "Chorus", "Bridge", "Slide 1"])
        #expect(parts[0].body == "Amazing grace\nhow sweet")
        let slides = parts.map { PresentationSlide(title: $0.label, bodyText: $0.body) }
        let back = ScheduleItem.composedText(from: slides, prefix: "Slide")
        #expect(ScheduleItem.composedSections(from: back, prefix: "Slide").map(\.label) == parts.map(\.label))
        #expect(!back.contains("[Slide 1]"))
    }

    /// Types keys into the real reference editor, with `selected` highlighted first.
    @MainActor
    private func typeReference(_ keys: String, over text: String = "Genesis 1:1", selecting selected: String? = nil) -> (text: String, selected: String) {
        let editor = ReferenceEditor(frame: NSRect(x: 0, y: 0, width: 300, height: 30))
        editor.isFieldEditor = true
        editor.string = text
        editor.setSelectedRange((text as NSString).range(of: selected ?? text))
        for key in keys { editor.insertText(String(key), replacementRange: NSRange(location: NSNotFound, length: 0)) }
        return (editor.string, (editor.string as NSString).substring(with: editor.selectedRange()))
    }

    @Test("Reference box: Space finishes the book, then selects the chapter, then the verse")
    @MainActor
    func testReferenceEntry() {
        // Typing over only the book used to leave "pro 1 1 1:1".
        #expect(typeReference("pro ", selecting: "Genesis") == ("Proverbs 1:1", "1"))
        #expect(typeReference("pro 1 1", selecting: "Genesis").text == "Proverbs 1:1")
        #expect(typeReference("pro 3 5", selecting: "Genesis").text == "Proverbs 3:5")

        // Space skips a part that's already right.
        #expect(typeReference("pro  5").text == "Proverbs 1:5")

        // From scratch, and over an old reference with bigger numbers.
        #expect(typeReference("jn 3 16", over: "").text == "John 3:16")
        #expect(typeReference("jn 3:16", over: "Psalms 119:105").text == "John 3:16")
        #expect(typeReference("jn3 16").text == "John 3:16")
        #expect(typeReference("ps 119 105").text == "Psalms 119:105")
        #expect(typeReference("1 cor 13:4-7").text == "1 Corinthians 13:4-7")
        #expect(typeReference("1cor 13 4").text == "1 Corinthians 13:4")
        #expect(typeReference("Proverbs 1:1").text == "Proverbs 1:1")
        #expect(typeReference("Song of Solomon 2:3").text == "Song of Solomon 2:3")

        // Unknown books are left as typed, and only Space or a colon completes anything.
        #expect(typeReference("xyz ").text == "xyz ")
        #expect(typeReference("pro").text == "pro")
        #expect(ReferenceEntry.complete("1") == nil)
        #expect(ReferenceEntry.complete("") == nil)
    }

    @Test("Choosing verses: click, Shift-click a range, ⌘-click separate ones, and typed lists")
    @MainActor
    func testVerseSelection() throws {
        var chosen = VerseSelection()
        chosen.click(0, shift: true) // nothing to measure from yet
        #expect(chosen.indices == [0])
        chosen.click(9, shift: true)
        #expect(chosen.indices == Set(0...9))
        chosen.click(4, shift: true) // a range can shrink again
        #expect(chosen.indices == Set(0...4))
        chosen.click(7, command: true)
        chosen.click(2, command: true)
        #expect(chosen.indices == [0, 1, 3, 4, 7])
        chosen.click(5)
        #expect(chosen.indices == [5] && !chosen.isMultiple)
        chosen.click(5, command: true)
        #expect(chosen.indices == [5]) // never empties
        chosen.click(2, shift: true)
        #expect(chosen.indices == [2, 3, 4, 5]) // upwards too

        #expect(VerseSelection.verseNumbers("1-10") == Set(1...10))
        #expect(VerseSelection.verseNumbers("10-8,3") == [3, 8, 9, 10])
        #expect(VerseSelection.verseNumbers("4-") == [4])
        #expect(VerseSelection.verseNumbers("1-99999999").count == 176)
        #expect(VerseSelection.verseNumbers("500-600").isEmpty)
        #expect(VerseSelection.text([7, 1, 2, 3, 9, 10]) == "1-3,7,9-10")

        #expect(try #require(ScripturePane.parse("gen 1:1-3,7")) == ("Genesis", 1, "1-3,7"))
        #expect(try #require(ScripturePane.parse("1 cor 13 4-7")) == ("1 Corinthians", 13, "4-7"))
        #expect(try #require(ScripturePane.parse("jn 3")) == ("John", 3, "1"))
        #expect(ScripturePane.parse("pro") == nil)
        #expect(typeReference("pro 3 5-7,9").text == "Proverbs 3:5-7,9")

        let genesis = BibleEngine.shared.getVersesForChapter(book: "Genesis", chapter: 1)
        let john = BibleEngine.shared.getVersesForChapter(book: "John", chapter: 3)
        #expect(ScheduleItem.scripture(Array(genesis[0..<10]))?.title == "Genesis 1:1-10")
        #expect(ScheduleItem.scripture([genesis[0], genesis[2], genesis[3]])?.title == "Genesis 1:1,3-4")
        #expect(ScheduleItem.scripture([genesis[0], john[15]])?.title == "Genesis 1:1; John 3:16")
    }

    @Test("Typing in the real Bible screen moves the selection and cues the verse")
    @MainActor
    func testReferenceFieldInWindow() async throws {
        let state = AppState(fusion: FusionEngine())
        let host = NSHostingView(rootView: ScripturePane(appState: state).frame(width: 800, height: 500))
        let window = NSWindow(contentRect: NSRect(x: -10000, y: -10000, width: 800, height: 500),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        defer { window.close() }
        func settle() async throws { try await Task.sleep(nanoseconds: 150_000_000); host.layoutSubtreeIfNeeded() }
        func find(_ view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.accessibilityLabel() == "Bible reference" { return field }
            return view.subviews.lazy.compactMap(find).first
        }
        try await settle()
        let field = try #require(find(host))
        #expect(field.stringValue == "Genesis 1:1")

        #expect(window.makeFirstResponder(field))
        let editor = try #require(field.currentEditor() as? ReferenceEditor)
        func type(_ keys: String) { for key in keys { editor.insertText(String(key), replacementRange: NSRange(location: NSNotFound, length: 0)) } }

        editor.setSelectedRange((editor.string as NSString).range(of: "Genesis"))
        type("pro ")
        try await settle()
        #expect(field.stringValue == "Proverbs 1:1")
        #expect(editor.selectedRange() == NSRange(location: 9, length: 1)) // still there after SwiftUI updates
        #expect(state.fusion.cuedItem?.title.contains("Proverbs 1") == true)

        type("3")
        try await settle()
        type(" ")
        try await settle()
        #expect(editor.selectedRange() == NSRange(location: 11, length: 1))
        type("5")
        try await settle()
        #expect(field.stringValue == "Proverbs 3:5")
        #expect(state.fusion.cuedItem?.title.contains("Proverbs 3") == true)
        #expect(state.fusion.activeItem?.title.contains("Proverbs") != true) // typing never goes live

        // One verse brings its chapter; several bring only themselves.
        #expect((state.fusion.cuedItem?.slides.count ?? 0) > 10)
        type("-7,9")
        try await settle()
        #expect(field.stringValue == "Proverbs 3:5-7,9")
        #expect(state.fusion.cuedItem?.title == "Proverbs 3:5-7,9")
        #expect(state.fusion.cuedItem?.slides.map(\.title) == ["Proverbs 3:5", "Proverbs 3:6", "Proverbs 3:7", "Proverbs 3:9"])
        #expect(state.fusion.cuedSlideIndex == 0)

        // The preacher names a verse: the box and Preview go there, with nothing on the screen.
        let follower = VerseFollower.shared
        #expect(follower.pane != nil)
        let live = state.fusion.activeItem?.id
        follower.pane?.open(HeardPassage(book: "Revelation", chapter: 2, startVerse: 5, source: .reference))
        try await settle()
        #expect(field.stringValue == "Revelation 2:5")
        #expect(state.fusion.cuedItem?.title.contains("Revelation 2") == true && state.fusion.cuedSlideIndex == 4)
        #expect(state.fusion.activeItem?.id == live)
    }

    @Test("Removing an input asks first whenever the audience can see it")
    @MainActor
    func testOnAirInputs() {
        let state = AppState()
        state.newSetup()
        for n in 1...3 { state.addInput(VideoInput(channelIndex: n, name: "R\(n)", type: .colorBars), preservePreview: true) }
        state.selectProgramInput(1)
        state.selectPreviewInput(2)
        func onAir() -> [Bool] { state.inputs.map { state.isOnAir($0) } }
        #expect(onAir() == [true, false, false])
        state.tBarPosition = 0.3
        #expect(onAir() == [true, true, false])
        state.tBarPosition = 0
        state.togglePictureInPicture(inputId: state.inputs[2].id)
        #expect(onAir() == [true, false, true])
        state.clearAllOverlays()
        #expect(onAir() == [true, false, false])
    }

    @Test("Text style: older files open, new settings survive saving, and size stays in range")
    @MainActor
    func testTextStyle() throws {
        let old = try JSONDecoder().decode(SlideTextStyle.self, from: Data(#"{"fontName":"Georgia","sizeScale":1.2,"isBold":false}"#.utf8))
        #expect(old == SlideTextStyle(fontName: "Georgia", sizeScale: 1.2, isBold: false))
        #expect(old.horizontal == .center && old.vertical == .middle)

        var style = SlideTextStyle(fontName: "Futura", sizeScale: 1, horizontal: .left, vertical: .bottom)
        #expect(try JSONDecoder().decode(SlideTextStyle.self, from: JSONEncoder().encode(style)) == style)
        style.horizontal = .center
        style.vertical = .middle
        #expect(style == SlideTextStyle(fontName: "Futura", sizeScale: 1))

        style.sizeScale = 1.04 // an old in-between size from the slider
        style.changeSize(by: 1)
        #expect(abs(style.sizeScale - 1.1) < 0.0001)
        for _ in 0..<40 { style.changeSize(by: 1) }
        #expect(style.sizeScale == 2.5)
        for _ in 0..<40 { style.changeSize(by: -1) }
        #expect(style.sizeScale == 0.5)

        // Slides with their own looks are never flattened by the words editor.
        let a = PresentationSlide(title: "1", bodyText: "a"), b = PresentationSlide(title: "2", bodyText: "b", textStyle: style)
        #expect(ScheduleItemEditor.haveOneLook([a, a.duplicated()]))
        #expect(!ScheduleItemEditor.haveOneLook([a, b]))
    }

    @Test("A projector window only ever goes to its own screen")
    func testScreenMatch() {
        let mac: (id: CGDirectDisplayID?, name: String) = (1, "Built-in"), goStream: (id: CGDirectDisplayID?, name: String) = (5, "GoStream")
        #expect(ScreenMatch.index(id: 5, name: "GoStream", in: [mac, goStream]) == 1)
        #expect(ScreenMatch.index(id: 5, name: "GoStream", in: [mac]) == nil)               // unplugged: never the Mac's own screen
        #expect(ScreenMatch.index(id: 5, name: "GoStream", in: [(9, "GoStream"), mac]) == 0) // back with a new number
        #expect(ScreenMatch.index(id: 5, name: "GoStream", in: [mac, (5, "TV")]) == nil)    // number reused by another screen
        #expect(ScreenMatch.index(id: 5, name: "TV", in: [(6, "TV"), (7, "TV")]) == nil)    // can't tell which
        #expect(ScreenOutputState.showing("TV").isShowing && !ScreenOutputState.disconnected("TV").isShowing)
    }

    @Test("Inputs are never cut off or stretched, at any window size or number per row")
    @MainActor
    func testInputGridAlwaysFits() {
        for size in [CGSize(width: 800, height: 190), CGSize(width: 1230, height: 270), CGSize(width: 1500, height: 450)] {
            for perRow in 3...8 {
                let grid = InputMatrixView.grid(in: size, perRow: perRow)
                #expect(CGFloat(grid.columns) * (grid.tileWidth + 8) - 8 <= size.width - 16)
                #expect(grid.tileWidth >= 184)
                let height = (grid.tileWidth - 8) * 9 / 16 + 77
                #expect(height <= max(size.height - 8, 176 * 9 / 16 + 77) + 1)
            }
        }
    }

    @Test("Mute-all is one toggle: mutes every channel, then unmutes every channel")
    @MainActor
    func testToggleMuteAll() {
        let audio = AudioMixerEngine.shared
        let savedChannels = audio.channels
        defer { audio.channels = savedChannels }
        
        audio.channels = [
            AudioChannel(source: .videoInput(UUID()), name: "A", sourceName: "A"),
            AudioChannel(source: .videoInput(UUID()), name: "B", sourceName: "B", isMuted: true)
        ]
        
        audio.toggleMuteAll()
        #expect(audio.channels.allSatisfy { $0.isMuted })
        
        audio.toggleMuteAll()
        #expect(audio.channels.allSatisfy { !$0.isMuted })
    }
    
    @Test("Deleting a live schedule item and undoing restores it to air")
    @MainActor
    func testScheduleItemUndo() {
        let fusion = FusionEngine.shared
        let savedSchedule = fusion.schedule
        let savedActiveItem = fusion.activeItem
        let savedActiveSlide = fusion.activeSlide
        defer {
            fusion.loadSchedule(savedSchedule)
            fusion.activeItem = savedActiveItem
            fusion.activeSlide = savedActiveSlide
        }
        
        let item = ScheduleItem(
            title: "Announcements", subtitle: "", type: .media,
            slides: [PresentationSlide(title: "Slide 1", bodyText: "Welcome",
                                       background: .color("#112233"),
                                       textStyle: SlideTextStyle(fontName: "Helvetica", sizeScale: 1.2, isBold: false))]
        )
        fusion.schedule = [item]
        fusion.selectSlide(item: item, slideIndex: 0)
        #expect(fusion.activeItem?.id == item.id)
        
        fusion.removeItem(item.id)
        #expect(fusion.activeItem == nil) // the projector cleared
        #expect(fusion.lastRemovedItem != nil)
        
        fusion.restoreRemovedItem()
        #expect(fusion.schedule.count == 1 && fusion.schedule[0].id == item.id)
        #expect(fusion.activeItem?.id == item.id) // and ⌘Z brought it back live
        #expect(fusion.lastRemovedItem == nil)
    }
    
    // MARK: - Audio Follow Video & Metering Tests
    
    @Test("Video soundtracks get mixer channels that follow Program")
    @MainActor
    func testAudioFollowVideo() {
        let audio = AudioMixerEngine.shared
        let sermon = VideoInput(channelIndex: 1, name: "Sermon Bumper", type: .videoFile)
        let cam = VideoInput(channelIndex: 2, name: "Cam", type: .camera)
        audio.syncVideoChannels(inputs: [sermon, cam])
        
        // Only the video input gets a soundtrack channel, following the picture by default
        let channel = audio.channels.first { $0.source == .videoInput(sermon.id) }
        #expect(channel?.audioFollowVideo == true)
        #expect(!audio.channels.contains { $0.source == .videoInput(cam.id) })
        
        // Muted while the camera is on Program, live once the video is
        audio.handleAudioFollowVideo(programInputID: cam.id)
        #expect(audio.channels.first { $0.source == .videoInput(sermon.id) }.map(audio.isAudible) == false)
        audio.handleAudioFollowVideo(programInputID: sermon.id)
        #expect(audio.channels.first { $0.source == .videoInput(sermon.id) }.map(audio.isAudible) == true)
        
        // Removing the input removes its channel
        audio.syncVideoChannels(inputs: [cam])
        #expect(!audio.channels.contains { $0.source == .videoInput(sermon.id) })
    }
    
    // MARK: - Output Routing & Display Manager Tests
    
    @Test("Output Routing Manager correctly manages destinations and screen discovery")
    @MainActor
    func testOutputRoutingManager() {
        let routing = OutputRoutingManager.shared
        routing.refreshScreens()
        
        #expect(!routing.screens.isEmpty)
        #expect(routing.screens.contains(where: { $0.isMain }))
        
        // Test source routing change
        routing.fohSource = .cleanSlides
        #expect(routing.fohSource == .cleanSlides)
        
        routing.fohSource = .programBus
        #expect(routing.fohSource == .programBus)
        
        // Test Virtual Camera toggle
        let initialVCam = routing.isVirtualCameraActive
        routing.toggleVirtualCamera()
        #expect(routing.isVirtualCameraActive == !initialVCam)
        routing.toggleVirtualCamera()
        #expect(routing.isVirtualCameraActive == initialVCam)
        
        // Test NDI toggle
        let initialNDI = routing.isNDIOutputActive
        routing.toggleNDI()
        #expect(routing.isNDIOutputActive == !initialNDI)
        routing.toggleNDI()
        #expect(routing.isNDIOutputActive == initialNDI)
    }
    
    // MARK: - Transition Shaders & Geometric Mask Tests
    
    @Test("WipeClipShape computes accurate horizontal clipping paths")
    func testWipeClipShape() {
        let testRect = CGRect(x: 0, y: 0, width: 1920, height: 1080)
        
        // Wipe from left at 0%
        let wipe0 = WipeClipShape(progress: 0.0, fromLeft: true)
        let path0 = wipe0.path(in: testRect)
        #expect(path0.boundingRect.width == 0.0)
        
        // Wipe from left at 50%
        let wipe50 = WipeClipShape(progress: 0.5, fromLeft: true)
        let path50 = wipe50.path(in: testRect)
        #expect(path50.boundingRect.width == 960.0)
        
        // Wipe from left at 100%
        let wipe100 = WipeClipShape(progress: 1.0, fromLeft: true)
        let path100 = wipe100.path(in: testRect)
        #expect(path100.boundingRect.width == 1920.0)
    }
    
    // MARK: - VideoInput Settings Inspector Tests
    
    @Test("VideoInput settings mutate color adjustments, aspect ratio, and audio gain")
    func testVideoInputSettings() {
        var input = VideoInput(
            channelIndex: 1,
            name: "Test Cam",
            type: .camera
        )
        
        #expect(input.brightness == 0.0)
        #expect(input.contrast == 1.0)
        #expect(input.aspectRatioMode == .fit)
        
        input.brightness = 0.15
        input.contrast = 1.25
        input.saturation = 1.10
        input.aspectRatioMode = .fill
        input.zoom = 1.30
        input.audioGain = 3.5
        input.audioFollowVideo = true
        
        #expect(input.brightness == 0.15)
        #expect(input.contrast == 1.25)
        #expect(input.saturation == 1.10)
        #expect(input.aspectRatioMode == .fill)
        #expect(input.zoom == 1.30)
        #expect(input.audioGain == 3.5)
        #expect(input.audioFollowVideo == true)
    }
    
    // MARK: - Project Preset & Persistence Tests
    
    @Test("StudioPreset encodes and decodes losslessly via JSON")
    func testPresetSerialization() throws {
        let preset = StudioPreset(
            name: "Sunday Service 10AM",
            inputs: [
                VideoInput(channelIndex: 1, name: "Pulpit PTZ", type: .camera, brightness: 0.1, zoom: 1.2),
                VideoInput(channelIndex: 2, name: "Choir Cam", type: .camera, contrast: 1.3),
                VideoInput(channelIndex: 3, name: "Worship Lyrics", type: .presentation)
            ],
            programInputIndex: 1,
            previewInputIndex: 2,
            transition: TransitionConfig(type: .wipeLeft, durationMs: 750.0),
            tBarPosition: 0.25,
            isFTB: false,
            overlays: [
                OverlayChannel(id: 1, placement: .lowerThird, animation: .fade, isActive: true, customTitle: "Scripture Lower Third")
            ],
            doubleClickSendsToLive: true,
            showQuickPresentationBar: true,
            activeStudioTab: 0,
            fohSource: .programBus,
            selectedFOHScreenIndex: 1,
            selectedStageScreenIndex: 0,
            isVirtualCameraActive: true,
            isNDIOutputActive: false,
            ndiChannelName: "AetherCast-Main"
        )
        
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(preset)
        #expect(!data.isEmpty)
        
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(StudioPreset.self, from: data)
        
        #expect(decoded.name == "Sunday Service 10AM")
        #expect(decoded.inputs.count == 3)
        #expect(decoded.inputs[0].name == "Pulpit PTZ")
        #expect(decoded.inputs[0].zoom == 1.2)
        #expect(decoded.programInputIndex == 1)
        #expect(decoded.previewInputIndex == 2)
        #expect(decoded.transition.type == .wipeLeft)
        #expect(decoded.transition.durationMs == 750.0)
        #expect(decoded.overlays.count == 1)
        #expect(decoded.overlays[0].isActive == true)
        #expect(decoded.fohSource == .programBus)
        #expect(decoded.selectedFOHScreenIndex == 1)
        #expect(decoded.isVirtualCameraActive == true)
    }
    
    @Test("ProjectPersistenceManager saves and loads preset file roundtrip")
    @MainActor
    func testPersistenceFileRoundtrip() throws {
        let manager = ProjectPersistenceManager.shared
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("TestService_\(UUID().uuidString).aethercast")
        
        defer {
            try? FileManager.default.removeItem(at: fileURL)
        }
        
        let preset = StudioPreset(
            name: "Midweek Bible Study",
            inputs: [
                VideoInput(channelIndex: 1, name: "Pastor Mic Cam", type: .camera)
            ],
            programInputIndex: 1,
            previewInputIndex: 1
        )
        
        try manager.saveToFile(preset: preset, url: fileURL)
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        
        let loaded = try manager.loadFromFile(url: fileURL)
        #expect(loaded.name == "Midweek Bible Study")
        #expect(loaded.inputs.count == 1)
        #expect(loaded.inputs[0].name == "Pastor Mic Cam")
    }
    
    @Test("AppState newSetup provides clean state and applyPreset restores full configuration")
    @MainActor
    func testAppStatePresetLifecycle() {
        let state = AppState.shared
        
        // Reset to new clean setup (0 inputs)
        state.newSetup()
        #expect(state.inputs.isEmpty)
        #expect(state.currentProjectName == "Untitled Setup")
        #expect(state.currentProjectURL == nil)
        
        // Add single input
        let camInput = VideoInput(channelIndex: 1, name: "Main Cam", type: .camera)
        state.addInput(camInput)
        #expect(state.inputs.count == 1)
        #expect(state.programInputIndex == 1)
        #expect(state.previewInputIndex == 1)
        
        // Apply custom preset
        let customPreset = StudioPreset(
            name: "Youth Night Setup",
            inputs: [
                VideoInput(channelIndex: 1, name: "Live Band", type: .camera),
                VideoInput(channelIndex: 2, name: "Stage Left", type: .camera)
            ],
            programInputIndex: 2,
            previewInputIndex: 1
        )
        state.applyPreset(customPreset)
        
        #expect(state.currentProjectName == "Youth Night Setup")
        #expect(state.inputs.count == 2)
        #expect(state.programInputIndex == 2)
        #expect(state.previewInputIndex == 1)
    }
    
    @Test("YouTubeURLParser accurately extracts video IDs from all standard YouTube link formats")
    func testYouTubeURLParser() {
        // Standard watch link
        let id1 = YouTubeURLParser.extractVideoId(from: "https://www.youtube.com/watch?v=dQw4w9WgXcQ")
        #expect(id1 == "dQw4w9WgXcQ")
        
        // Shortened youtu.be link
        let id2 = YouTubeURLParser.extractVideoId(from: "https://youtu.be/dQw4w9WgXcQ?t=42")
        #expect(id2 == "dQw4w9WgXcQ")
        
        // Embed link
        let id3 = YouTubeURLParser.extractVideoId(from: "https://www.youtube.com/embed/dQw4w9WgXcQ")
        #expect(id3 == "dQw4w9WgXcQ")
        
        // Live stream link
        let id4 = YouTubeURLParser.extractVideoId(from: "https://www.youtube.com/live/dQw4w9WgXcQ?feature=share")
        #expect(id4 == "dQw4w9WgXcQ")
        
        // Shorts link
        let id5 = YouTubeURLParser.extractVideoId(from: "https://www.youtube.com/shorts/dQw4w9WgXcQ")
        #expect(id5 == "dQw4w9WgXcQ")
        
        // Direct 11-char ID
        let id6 = YouTubeURLParser.extractVideoId(from: "dQw4w9WgXcQ")
        #expect(id6 == "dQw4w9WgXcQ")
        
        // Thumbnail & embed URLs
        let thumb = YouTubeURLParser.thumbnailURL(for: "dQw4w9WgXcQ")
        #expect(thumb?.absoluteString == "https://img.youtube.com/vi/dQw4w9WgXcQ/hqdefault.jpg")
        
        let embed = YouTubeURLParser.embedURL(for: "dQw4w9WgXcQ")
        #expect(embed?.host == "www.youtube-nocookie.com")
    }
    
    @Test("Web / YouTube Stream video input persists web URL and decodes correctly")
    func testWebUrlInput() throws {
        let input = VideoInput(
            channelIndex: 4,
            name: "Pastor Intro Clip",
            type: .webUrl,
            webURLString: "https://youtu.be/dQw4w9WgXcQ"
        )
        #expect(input.type == .webUrl)
        #expect(input.type.title == "YouTube / Web Stream")
        #expect(input.youtubeVideoId == "dQw4w9WgXcQ")
        
        let data = try JSONEncoder().encode(input)
        let decoded = try JSONDecoder().decode(VideoInput.self, from: data)
        #expect(decoded.webURLString == "https://youtu.be/dQw4w9WgXcQ")
        #expect(decoded.youtubeVideoId == "dQw4w9WgXcQ")
    }
    
    @Test("Default service schedule builds with Genesis 1:1 scripture")
    @MainActor
    func testDefaultScheduleGenesis() {
        let fusion = FusionEngine()
        fusion.buildDefaultSchedule()
        let scriptureItem = fusion.schedule.first(where: { $0.type == .scripture })
        #expect(scriptureItem != nil)
        #expect(scriptureItem?.title.contains("Genesis 1:1") == true)
    }
}


@MainActor
@Test("Slide art is saved exactly, and older themes still open")
func testArtworkSaving() throws {
    let art = Artwork(.mendedGold, seed: 4242, palette: 2)
    let theme = PresentationTheme(background: .artwork(art), textStyle: art.design.textStyle)
    #expect(try JSONDecoder().decode(PresentationTheme.self, from: JSONEncoder().encode(theme)) == theme)

    let old = Data(#"{"background":{"motion":{"_0":2}},"textStyle":{"sizeScale":1,"isBold":true}}"#.utf8)
    #expect(try JSONDecoder().decode(PresentationTheme.self, from: old).background == .motion(2))

    let next = art.newVersion()
    #expect(next.design == art.design && next.palette == art.palette && next.seed != art.seed)
    for design in Artwork.Design.allCases {
        #expect(design.palettes.count == 3)
        if let font = design.textStyle.fontName {
            #expect(NSFontManager.shared.availableFontFamilies.contains(font), "\(font) isn't on this Mac")
        }
    }
}

/// Every design, in every colour and several versions, at the size and place the words go.
@MainActor
@Test("White words stay readable on every piece of art")
func testArtworkReadability() async throws {
    func luminance(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Double {
        func linear(_ v: UInt8) -> Double {
            let c = Double(v) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
    }
    let width = 480, height = 270
    for design in Artwork.Design.allCases {
        for palette in 0..<3 {
            for seed in [1, 7, 4242] {
                await Task.yield() // let other tests run between pictures
                // Words that take up no room, so only the art and its shading are measured.
                let slide = PresentationSlide(title: "", bodyText: " ", background: .artwork(Artwork(design, seed: seed, palette: palette)),
                                              textStyle: design.textStyle)
                let renderer = ImageRenderer(content: SlideCanvas(slide: slide, itemType: .song).frame(width: CGFloat(width), height: CGFloat(height)))
                renderer.scale = 1
                let image = try #require(renderer.cgImage)
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                let context = try #require(CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                                     space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                let right = design.textStyle.horizontal == .left ? 0.69 : 0.93
                var values: [Double] = []
                for y in stride(from: height / 14, to: height * 13 / 14, by: 2) {
                    for x in stride(from: width * 7 / 100, to: Int(Double(width) * right), by: 2) {
                        let i = (y * width + x) * 4
                        values.append(luminance(pixels[i], pixels[i + 1], pixels[i + 2]))
                    }
                }
                values.sort()
                // Thin details, such as a gold seam, can be brighter: the words have their own shadow.
                let contrast = 1.05 / (values[values.count * 95 / 100] + 0.05)
                #expect(contrast >= 4.5, "\(design.title), \(design.palettes[palette]), version \(seed): \(contrast)")
            }
        }
    }
}
