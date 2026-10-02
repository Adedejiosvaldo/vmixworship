import Foundation
import SwiftUI
import Combine

public enum PresentationProjectionMode: String, CaseIterable, Identifiable, Sendable {
    case both = "Both (FOH + Stream Lower-Third)"
    case fohOnly = "FOH Projector Only"
    case streamOnly = "Live Stream Only"
    case off = "Display Blackout"
    
    public var id: String { rawValue }
    
    public var badgeColor: Color {
        switch self {
        case .both: return BroadcastColors.cueCyan
        case .fohOnly: return BroadcastColors.worshipPurple
        case .streamOnly: return BroadcastColors.overlayAmber
        case .off: return Color.gray
        }
    }
}

@MainActor
public final class FusionEngine: ObservableObject {
    public static let shared = FusionEngine()
    
    // Order of Service Schedule
    @Published public var schedule: [ScheduleItem] = []
    @Published public var selectedScheduleItemId: UUID?
    
    // Active Presentation State (On-Air Program)
    @Published public var activeItem: ScheduleItem?
    @Published public var activeSlide: PresentationSlide?
    @Published public var projectionMode: PresentationProjectionMode = .both
    
    // Cued Presentation State (Standby Preview Deck)
    @Published public var cuedItem: ScheduleItem?
    @Published public var cuedSlide: PresentationSlide?
    @Published public var cuedSlideIndex: Int = 0
    
    // Instant Live Modifiers
    @Published public var isBlackout: Bool = false
    @Published public var isTextCleared: Bool = false
    @Published public var isLogoActive: Bool = false
    @Published public var isLowerThirdArmedOnDSK1: Bool = true
    
    // Lower Third Styling
    @Published public var lowerThirdTitle: String = ""
    @Published public var lowerThirdSubtitle: String = ""
    @Published public var lowerThirdBadge: String = ""
    
    public init() {
        buildDefaultSchedule()
    }
    
    public func buildDefaultSchedule() {
        var items: [ScheduleItem] = []
        
        // 1. Pre-Service Countdown
        items.append(ScheduleItem(
            title: "Pre-Service Countdown",
            subtitle: "5:00 Service Countdown Video Loop",
            type: .countdown,
            slides: [
                PresentationSlide(
                    title: "Countdown Loop",
                    bodyText: "Service Starts in 5:00\nPlease find your seats",
                    headerText: "SUNDAY MORNING WORSHIP",
                    backgroundMotionIndex: 5
                )
            ]
        ))
        
        // 2. Worship Song 1: Way Maker
        let wayMaker = SongLibrary.shared.defaultSongs[0]
        let wayMakerSlides = wayMaker.sections.map { sec in
            PresentationSlide(
                title: sec.label,
                bodyText: sec.lyrics,
                headerText: "\(wayMaker.title) • \(wayMaker.key)",
                footerText: "CCLI Song # \(wayMaker.ccliNumber)",
                backgroundMotionIndex: 0
            )
        }
        items.append(ScheduleItem(
            title: "Song: Way Maker",
            subtitle: "\(wayMaker.author) (Key of \(wayMaker.key))",
            type: .song,
            slides: wayMakerSlides
        ))
        
        // 3. Worship Song 2: Goodness of God
        let goodness = SongLibrary.shared.defaultSongs[2]
        let goodnessSlides = goodness.sections.map { sec in
            PresentationSlide(
                title: sec.label,
                bodyText: sec.lyrics,
                headerText: "\(goodness.title) • \(goodness.key)",
                footerText: "CCLI Song # \(goodness.ccliNumber)",
                backgroundMotionIndex: 1
            )
        }
        items.append(ScheduleItem(
            title: "Song: Goodness of God",
            subtitle: "\(goodness.author) (Key of \(goodness.key))",
            type: .song,
            slides: goodnessSlides
        ))
        
        // 4. Scripture Reading: John 3:16-18
        let verses = BibleEngine.shared.fetchVerses(query: ScriptureQuery(book: "John", chapter: 3, startVerse: 16, endVerse: 18))
        let scriptureSlides = verses.map { v in
            PresentationSlide(
                title: "\(v.book) \(v.chapter):\(v.verse)",
                bodyText: v.text,
                headerText: "SCRIPTURE READING",
                footerText: "\(v.translation.rawValue)",
                backgroundMotionIndex: 2
            )
        }
        items.append(ScheduleItem(
            title: "Scripture: John 3:16-18",
            subtitle: "Pastor Marcus Vance (KJV)",
            type: .scripture,
            slides: scriptureSlides
        ))
        
        // 5. Sermon Presentation
        items.append(ScheduleItem(
            title: "Sermon: The Unstoppable Gospel",
            subtitle: "Romans 8:28-39 • Pastor Marcus Vance",
            type: .sermon,
            slides: [
                PresentationSlide(
                    title: "Sermon Title",
                    bodyText: "THE UNSTOPPABLE GOSPEL\nGod is Working All Things Together",
                    headerText: "PASTOR MARCUS VANCE",
                    footerText: "Senior Pastor • Grace Sanctuary",
                    backgroundMotionIndex: 3
                ),
                PresentationSlide(
                    title: "Point 1",
                    bodyText: "1. God's Purpose Cannot Be Thwarted\nHe is in control through every trial.",
                    headerText: "ROMANS 8:28",
                    backgroundMotionIndex: 3
                ),
                PresentationSlide(
                    title: "Point 2",
                    bodyText: "2. Nothing Can Separate Us\nNeither death, nor life, nor hardship.",
                    headerText: "ROMANS 8:38-39",
                    backgroundMotionIndex: 3
                )
            ]
        ))
        
        self.schedule = items
        self.selectedScheduleItemId = items.first?.id
        self.activeItem = items[1] // Start live on Way Maker
        self.activeSlide = items[1].slides.first
        self.cuedItem = items[2]   // Start cued on Goodness of God
        self.cuedSlide = items[2].slides.first
        self.cuedSlideIndex = 0
        updateLowerThirdFormatted()
    }
    
    public func cueSlide(item: ScheduleItem, slideIndex: Int) {
        guard slideIndex >= 0 && slideIndex < item.slides.count else { return }
        self.cuedItem = item
        self.cuedSlideIndex = slideIndex
        self.cuedSlide = item.slides[slideIndex]
        self.selectedScheduleItemId = item.id
    }
    
    public func goLive() {
        if let item = cuedItem {
            selectSlide(item: item, slideIndex: cuedSlideIndex)
        }
    }
    
    public func selectSlide(item: ScheduleItem, slideIndex: Int) {
        var mutableItem = item
        guard slideIndex >= 0 && slideIndex < mutableItem.slides.count else { return }
        mutableItem.activeSlideIndex = slideIndex
        
        if let idx = schedule.firstIndex(where: { $0.id == item.id }) {
            schedule[idx] = mutableItem
        }
        
        self.activeItem = mutableItem
        self.activeSlide = mutableItem.slides[slideIndex]
        self.isBlackout = false
        self.isTextCleared = false
        
        updateLowerThirdFormatted()
    }
    
    public func nextSlide() {
        guard let item = activeItem else { return }
        let nextIdx = item.activeSlideIndex + 1
        if nextIdx < item.slides.count {
            selectSlide(item: item, slideIndex: nextIdx)
        } else {
            // Advance to next schedule item
            if let currentItemIdx = schedule.firstIndex(where: { $0.id == item.id }),
               currentItemIdx + 1 < schedule.count {
                let nextItem = schedule[currentItemIdx + 1]
                selectSlide(item: nextItem, slideIndex: 0)
            }
        }
    }
    
    public func previousSlide() {
        guard let item = activeItem else { return }
        let prevIdx = item.activeSlideIndex - 1
        if prevIdx >= 0 {
            selectSlide(item: item, slideIndex: prevIdx)
        } else {
            // Jump to previous schedule item's last slide
            if let currentItemIdx = schedule.firstIndex(where: { $0.id == item.id }),
               currentItemIdx - 1 >= 0 {
                let prevItem = schedule[currentItemIdx - 1]
                selectSlide(item: prevItem, slideIndex: max(0, prevItem.slides.count - 1))
            }
        }
    }
    
    public func presentQuickScripture(verse: ScriptureVerse) {
        presentQuickScripture(verses: [verse])
    }
    
    public func presentQuickScripture(verses: [ScriptureVerse]) {
        guard !verses.isEmpty else { return }
        
        let first = verses[0]
        let citation = verses.count == 1 ?
            "\(first.book) \(first.chapter):\(first.verse)" :
            "\(first.book) \(first.chapter):\(first.verse)-\(verses.last!.verse)"
        
        let slides = verses.map { v in
            PresentationSlide(
                title: "\(v.book) \(v.chapter):\(v.verse)",
                bodyText: v.text,
                headerText: "\(v.book.uppercased()) \(v.chapter):\(v.verse)",
                footerText: "\(v.translation.code) • Holy Bible",
                backgroundMotionIndex: 2
            )
        }
        
        let quickItem = ScheduleItem(
            title: citation,
            subtitle: "\(verses.count) Verse\(verses.count > 1 ? "s" : "") (\(first.translation.code))",
            type: .scripture,
            slides: slides,
            activeSlideIndex: 0,
            isLiveFOH: true,
            isLiveStreamOverlay: true
        )
        
        self.activeItem = quickItem
        self.activeSlide = slides[0]
        self.isBlackout = false
        self.isTextCleared = false
        
        updateLowerThirdFormatted()
    }
    
    private func updateLowerThirdFormatted() {
        guard let slide = activeSlide, let item = activeItem else {
            lowerThirdTitle = ""
            lowerThirdSubtitle = ""
            lowerThirdBadge = ""
            return
        }
        
        switch item.type {
        case .song:
            self.lowerThirdBadge = slide.title // e.g. "Verse 1" or "Chorus"
            self.lowerThirdTitle = slide.bodyText
            self.lowerThirdSubtitle = item.title.replacingOccurrences(of: "Song: ", with: "")
        case .scripture:
            self.lowerThirdBadge = slide.title // e.g. "John 3:16"
            self.lowerThirdTitle = slide.bodyText
            self.lowerThirdSubtitle = slide.footerText ?? "Holy Bible"
        case .sermon:
            self.lowerThirdBadge = slide.headerText ?? "SERMON"
            self.lowerThirdTitle = slide.bodyText
            self.lowerThirdSubtitle = item.subtitle
        case .countdown, .media, .switcherCue:
            self.lowerThirdBadge = item.title
            self.lowerThirdTitle = slide.bodyText
            self.lowerThirdSubtitle = slide.headerText ?? ""
        }
    }
}
