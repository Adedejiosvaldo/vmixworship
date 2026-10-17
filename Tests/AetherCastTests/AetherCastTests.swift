import Testing
import Foundation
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
        
        // 66 Books verification
        #expect(engine.books.count == 66)
    }
    
    // MARK: - Song Library Tests
    
    @Test("Song Library contains preloaded worship songs with valid sections")
    func testSongLibrary() {
        let lib = SongLibrary.shared
        #expect(lib.defaultSongs.count >= 5)
        
        let wayMaker = lib.defaultSongs.first { $0.title == "Way Maker" }
        #expect(wayMaker != nil)
        #expect(wayMaker?.sections.count ?? 0 >= 4)
        
        let hasChorus = wayMaker?.sections.contains { $0.type == .chorus } ?? false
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
    
    @Test("Input removal deletes input and safely re-indexes channels")
    @MainActor
    func testRemoveInput() {
        let state = AppState.shared
        let initialCount = state.inputs.count
        guard initialCount >= 2 else { return }
        
        let targetId = state.inputs[1].id
        state.removeInput(id: targetId)
        
        #expect(state.inputs.count == initialCount - 1)
        #expect(!state.inputs.contains(where: { $0.id == targetId }))
        
        // Check sequential indexing 1...N
        for (idx, input) in state.inputs.enumerated() {
            #expect(input.channelIndex == idx + 1)
        }
        
        #expect(state.programInputIndex <= state.inputs.count)
        #expect(state.previewInputIndex <= state.inputs.count)
    }
    
    // MARK: - Audio Follow Video & Metering Tests
    
    @Test("Audio Mixer Audio-Follow-Video mutes unselected camera channels")
    @MainActor
    func testAudioFollowVideo() {
        let audio = AudioMixerEngine.shared
        
        // Set Cam 2 to AFV
        audio.channels[1].audioFollowVideo = true
        
        // Switch program to Input 1 (Cam 1)
        audio.handleAudioFollowVideo(activeProgramInputIndex: 1)
        #expect(audio.channels[1].isMuted == true)
        
        // Switch program to Input 2 (Cam 2)
        audio.handleAudioFollowVideo(activeProgramInputIndex: 2)
        #expect(audio.channels[1].isMuted == false)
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

