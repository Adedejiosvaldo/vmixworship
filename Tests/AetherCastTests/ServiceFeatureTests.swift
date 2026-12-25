import Foundation
import CoreImage
import Testing
@testable import AetherCast

@Suite("Service features")
@MainActor
struct ServiceFeatureTests {
    @Test("Two languages: a // line splits the words; both reach the stream and stage")
    func twoLanguages() {
        let slide = PresentationSlide(title: "Verse 1", bodyText: "Amazing grace how sweet the sound\n//\nOore ofe ohun to dun")
        #expect(slide.languages.first == "Amazing grace how sweet the sound")
        #expect(slide.languages.second == "Oore ofe ohun to dun")
        #expect(slide.plainText == "Amazing grace how sweet the sound\nOore ofe ohun to dun")
        let plain = PresentationSlide(title: "Verse 1", bodyText: "Just one language")
        #expect(plain.languages.second == nil && plain.plainText == "Just one language")
        // Typed in the item editor, the // stays with its slide.
        let parts = ScheduleItem.composedSections(from: "First\n//\nPrimero\n\nSecond\n//\nSegundo", prefix: "Verse")
        #expect(parts.count == 2 && parts[1].body == "Second\n//\nSegundo")
        // The lower third gets both, without the //.
        let fusion = FusionEngine()
        fusion.selectSlide(item: ScheduleItem(title: "Song", subtitle: "", type: .song, slides: [slide]), slideIndex: 0)
        #expect(fusion.lowerThirdTitle == "Amazing grace how sweet the sound\nOore ofe ohun to dun")
    }

    @Test("OpenLyrics with two languages imports as two-language slides")
    func openLyricsLanguages() throws {
        let xml = """
        <song xmlns="http://openlyrics.info/namespace/2009/song"><properties><titles><title>Grace</title></titles></properties>
        <lyrics><verse name="v1" lang="en"><lines>Amazing grace</lines></verse><verse name="v1" lang="yo"><lines>Oore ofe</lines></verse>
        <verse name="c" lang="en"><lines>My chains are gone</lines></verse></lyrics></song>
        """
        let song = try #require(OpenLyrics.song(from: Data(xml.utf8)))
        #expect(song.sections.count == 2)
        #expect(song.sections[0].lyrics == "Amazing grace\n//\nOore ofe")
        #expect(song.sections[1].lyrics == "My chains are gone")
    }

    @Test("Countdowns: a length from going live, or to a clock time, including past midnight")
    func countdowns() {
        let calendar = Calendar.current
        let nineFortyFive = calendar.date(bySettingHour: 9, minute: 45, second: 0, of: Date())!
        let toTen = PresentationSlide(title: "Countdown", bodyText: "", countdownToMinute: 10 * 60)
        #expect(toTen.countdownRemaining(since: nil, now: nineFortyFive) == 15 * 60)
        #expect(toTen.countdownRemaining(since: nil, now: nineFortyFive.addingTimeInterval(1800)) == 0) // running late: holds at 0
        let saturdayEvening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: Date())!
        #expect(toTen.countdownRemaining(since: nil, now: saturdayEvening) == 16 * 3600) // tomorrow's service
        let lateNight = calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Date())!
        let pastMidnight = PresentationSlide(title: "Countdown", bodyText: "", countdownToMinute: 15)
        #expect(pastMidnight.countdownRemaining(since: nil, now: lateNight) == 25 * 60)
        let fiveMinutes = PresentationSlide(title: "Countdown", bodyText: "", countdownSeconds: 300)
        #expect(fiveMinutes.countdownRemaining(since: nineFortyFive, now: nineFortyFive.addingTimeInterval(61)) == 239)
        #expect(fiveMinutes.countdownRemaining(since: nil, now: nineFortyFive) == 300)
        #expect(ScheduleItemEditor.nextHalfHour(after: calendar.date(bySettingHour: 9, minute: 41, second: 0, of: Date())!) == 600)
        #expect(ScheduleItemEditor.nextHalfHour(after: calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Date())!) == 0)
    }

    @Test("Announcements loop by themselves while live, and stop when something else goes live")
    func announcementLoop() async throws {
        let fusion = FusionEngine()
        var notices = ScheduleItem(title: "Notices", subtitle: "", type: .media,
                                   slides: (1...3).map { PresentationSlide(title: "Slide \($0)", bodyText: "\($0)") })
        notices.autoAdvanceSeconds = 1
        fusion.schedule = [notices]
        fusion.selectSlide(item: notices, slideIndex: 0)
        // Waits for each step rather than a fixed time: other tests can keep the Mac busy.
        func waitFor(_ index: Int) async throws {
            let deadline = Date().addingTimeInterval(60)
            while fusion.activeItem?.activeSlideIndex != index {
                guard Date() < deadline else { Issue.record("Never reached slide \(index + 1)"); return }
                try await Task.sleep(nanoseconds: 20_000_000)
            }
        }
        try await waitFor(1)
        try await waitFor(2)
        try await waitFor(0) // started again
        let song = ScheduleItem(title: "Song", subtitle: "", type: .song, slides: [PresentationSlide(title: "V1", bodyText: "x")])
        fusion.selectSlide(item: song, slideIndex: 0)
        #expect(fusion.loopSeconds == nil)
        try await Task.sleep(nanoseconds: 1_300_000_000)
        #expect(fusion.activeItem?.title == "Song")
    }

    @Test("A stinger shows the outgoing picture before its cut point and the incoming one after")
    func stinger() async throws {
        let url = try await makeTestVideo()
        defer { try? FileManager.default.removeItem(at: url) }
        let clip = StingerClip()
        try await clip.load(url)
        #expect(clip.isReady)
        #expect(abs((clip.durationMs ?? 0) - 1000) < 120)
        let size = CGSize(width: 64, height: 36)
        let red = CIImage(color: .red).cropped(to: CGRect(origin: .zero, size: size))
        let blue = CIImage(color: .blue).cropped(to: CGRect(origin: .zero, size: size))
        func centre(_ image: CIImage?) -> (UInt8, UInt8) {
            var pixel = [UInt8](repeating: 0, count: 4)
            CIContext().render(image!, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 32, y: 18, width: 1, height: 1),
                               format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
            return (pixel[0], pixel[2])
        }
        // A solid clip covers the pictures.
        #expect(centre(clip.composite(outgoing: red, incoming: blue, progress: 0.3, size: size)) != (255, 0))
        // A clip with transparency shows the picture underneath: outgoing first, incoming after the cut.
        let clear = CIContext().createCGImage(CIImage(color: .clear).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 36)),
                                              from: CGRect(x: 0, y: 0, width: 64, height: 36))!
        clip.setFramesForTesting(Array(repeating: clear, count: 30), duration: 1)
        #expect(centre(clip.composite(outgoing: red, incoming: blue, progress: 0.3, size: size)) == (255, 0))
        #expect(centre(clip.composite(outgoing: red, incoming: blue, progress: 0.7, size: size)) == (0, 255))
        clip.clear()
        #expect(clip.composite(outgoing: red, incoming: blue, progress: 0.7, size: size) == nil)
    }
}

@Suite("Timing in service files")
@MainActor
struct ServiceTimingTests {
    @Test("Counting down to a time and slides that play by themselves survive a service file")
    func roundTrip() throws {
        let countdown = ScheduleItem(title: "Countdown to 10:00", subtitle: "Countdown", type: .countdown,
                                     slides: [PresentationSlide(title: "Countdown", bodyText: "Soon", countdownToMinute: 600)])
        var news = ScheduleItem(title: "News", subtitle: "", type: .media,
                                slides: [PresentationSlide(title: "1", bodyText: "a"), PresentationSlide(title: "2", bodyText: "b")])
        news.autoAdvanceSeconds = 8
        let data = try Interchange.encode(Interchange.service(title: "S", items: [countdown, news]))
        let back = try #require(try Interchange.decodeService(data).items).compactMap { Interchange.scheduleItem(from: $0) }
        #expect(back.count == 2)
        #expect(back[0].type == .countdown && back[0].slides[0].countdownToMinute == 600 && back[0].slides[0].countdownSeconds == nil)
        #expect(back[1].autoAdvanceSeconds == 8 && back[1].type == .media)
    }

    @Test("A loop waits while the screen is blacked out, and never lifts it")
    func loopRespectsBlackout() async throws {
        let fusion = FusionEngine()
        var news = ScheduleItem(title: "News", subtitle: "", type: .media,
                                slides: [PresentationSlide(title: "1", bodyText: "a"), PresentationSlide(title: "2", bodyText: "b")])
        news.autoAdvanceSeconds = 1
        fusion.selectSlide(item: news, slideIndex: 0)
        fusion.isBlackout = true
        try await Task.sleep(for: .seconds(1.6))
        #expect(fusion.isBlackout && fusion.activeItem?.activeSlideIndex == 0)
        fusion.isBlackout = false
        for _ in 0..<60 where fusion.activeItem?.activeSlideIndex == 0 { try await Task.sleep(for: .milliseconds(100)) }
        #expect(fusion.activeItem?.activeSlideIndex == 1)
        fusion.loopSeconds = nil
    }
}
