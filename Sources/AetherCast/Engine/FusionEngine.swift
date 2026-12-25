import Foundation
import SwiftUI
import Combine

public enum PresentationProjectionMode: String, CaseIterable, Identifiable, Sendable {
    case both = "Projector + Stream"
    case fohOnly = "Projector Only"
    case streamOnly = "Stream Only"
    
    public var id: String { rawValue }
}

/// Where a slide render is going; used to honour `PresentationProjectionMode`.
public enum SlideDestination: Sendable {
    case projector
    case stream
}

@MainActor
public final class FusionEngine: ObservableObject {
    public static let shared = FusionEngine()
    
    // Order of Service Schedule
    @Published public var schedule: [ScheduleItem] = []
    @Published public var selectedScheduleItemId: UUID?
    /// The most recently deleted schedule item, so ⌘Z can put it back — live state included.
    @Published public internal(set) var lastRemovedItem: RemovedItemSnapshot?
    
    // Active Presentation State (On-Air Program)
    @Published public var activeItem: ScheduleItem?
    @Published public var activeSlide: PresentationSlide? {
        didSet {
            guard activeSlide?.id != oldValue?.id else { return }
            activeSlideStartedAt = activeSlide == nil ? nil : Date()
            // Taking a different item live ends the loop; an announcement loop starts its own.
            if activeItem?.id != loopItemID {
                if let seconds = activeItem?.autoAdvanceSeconds, seconds > 0, (activeItem?.slides.count ?? 0) > 1 {
                    loopSeconds = seconds
                } else if loopSeconds != nil {
                    loopSeconds = nil
                }
            }
            if case .feature(let url) = oldValue?.background { VideoPlayerEngine.shared.stopFeature(url: url) }
            if case .feature(let url) = activeSlide?.background { VideoPlayerEngine.shared.playFeature(url: url) }
        }
    }
    /// When the current live slide went live (drives countdown slides).
    @Published public private(set) var activeSlideStartedAt: Date?
    
    /// Seconds between slides while looping the live item (flyers before a service); nil = off.
    @Published public var loopSeconds: Int? { didSet { restartLoop() } }
    private var loopTask: Task<Void, Never>?
    private var loopItemID: UUID?
    
    private func restartLoop() {
        loopTask?.cancel()
        guard let seconds = loopSeconds, let item = activeItem, item.slides.count > 1 else { return }
        loopItemID = item.id
        loopTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(seconds) * 1_000_000_000)
                guard !Task.isCancelled, let self, let live = self.activeItem, live.id == self.loopItemID else { return }
                // Showing a slide lifts Blackout and Hide Text, which only the operator may do.
                if self.isBlackout || self.isTextCleared { continue }
                // Wrap to the first slide instead of moving on to the next schedule item.
                let next = (live.activeSlideIndex + 1) % live.slides.count
                self.selectSlide(item: live, slideIndex: next)
            }
        }
    }
    @Published public var projectionMode: PresentationProjectionMode = .both
    
    public func showsSlides(on destination: SlideDestination) -> Bool {
        switch (projectionMode, destination) {
        case (.fohOnly, .stream), (.streamOnly, .projector): return false
        default: return true
        }
    }
    
    // Cued Presentation State (Standby Preview Deck)
    @Published public var cuedItem: ScheduleItem?
    @Published public var cuedSlide: PresentationSlide?
    @Published public var cuedSlideIndex: Int = 0
    
    // Instant Live Modifiers
    @Published public var isBlackout: Bool = false
    @Published public var isTextCleared: Bool = false
    @Published public var isLogoActive: Bool = false
    
    // Lower Third Styling
    @Published public var lowerThirdTitle: String = ""
    @Published public var lowerThirdSubtitle: String = ""
    @Published public var lowerThirdBadge: String = ""
    
    /// Set while following a linked desk: slide keys drive the lead desk instead.
    public var slideForwarder: ((String) -> Void)?
    
    /// Starts with an empty schedule; schedules come from the open setup file.
    public init() {}
    
    /// Shows a slide received from a linked lead desk (no schedule changes).
    public func showLinked(item: ScheduleItem?, clear: Bool, black: Bool) {
        activeItem = item
        activeSlide = item?.currentSlide
        isTextCleared = clear
        isBlackout = black
        updateLowerThirdFormatted()
    }
    
    // MARK: - Schedule editing
    
    /// Replaces the schedule (e.g. when a setup file is opened) and clears live/cued state.
    public func loadSchedule(_ items: [ScheduleItem]) {
        schedule = items
        selectedScheduleItemId = items.first?.id
        activeItem = nil
        activeSlide = nil
        cuedItem = items.first
        cuedSlide = items.first?.slides.first
        cuedSlideIndex = 0
        updateLowerThirdFormatted()
    }
    
    public func addItem(_ item: ScheduleItem, after afterId: UUID? = nil) {
        if let afterId, let idx = schedule.firstIndex(where: { $0.id == afterId }) {
            schedule.insert(item, at: idx + 1)
        } else {
            schedule.append(item)
        }
        cueSlide(item: item, slideIndex: 0)
    }
    
    /// Saves edits to an item and refreshes it wherever it is cued or live.
    public func updateItem(_ item: ScheduleItem) {
        guard let idx = schedule.firstIndex(where: { $0.id == item.id }) else { return }
        schedule[idx] = item
        if cuedItem?.id == item.id {
            cuedItem = item
            cuedSlideIndex = min(cuedSlideIndex, max(0, item.slides.count - 1))
            cuedSlide = item.slides.indices.contains(cuedSlideIndex) ? item.slides[cuedSlideIndex] : nil
        }
        if activeItem?.id == item.id {
            var live = item
            live.activeSlideIndex = min(activeItem?.activeSlideIndex ?? 0, max(0, item.slides.count - 1))
            activeItem = live
            activeSlide = live.currentSlide
            updateLowerThirdFormatted()
        }
    }
    
    public func duplicateItem(_ id: UUID) {
        guard let item = schedule.first(where: { $0.id == id }) else { return }
        addItem(item.duplicated(), after: id)
    }
    
    public func removeItem(_ id: UUID) {
        guard let idx = schedule.firstIndex(where: { $0.id == id }) else { return }
        lastRemovedItem = RemovedItemSnapshot(item: schedule[idx], index: idx, wasLive: activeItem?.id == id, at: Date())
        schedule.remove(at: idx)
        if cuedItem?.id == id {
            cuedItem = schedule.first
            cuedSlideIndex = 0
            cuedSlide = schedule.first?.slides.first
        }
        if activeItem?.id == id {
            activeItem = nil
            activeSlide = nil
            updateLowerThirdFormatted()
        }
    }
    
    /// Restores the item deleted by `removeItem`, going back live with it if it was live.
    /// Returns its title, or nil when there is nothing to restore.
    @discardableResult
    public func restoreRemovedItem() -> String? {
        guard let snap = lastRemovedItem else { return nil }
        schedule.insert(snap.item, at: min(snap.index, schedule.count))
        lastRemovedItem = nil
        if snap.wasLive && activeItem == nil {
            activeItem = snap.item
            activeSlide = snap.item.slides.first
            updateLowerThirdFormatted()
        }
        return snap.item.title
    }
    
    public func moveItem(_ id: UUID, by offset: Int) {
        guard let idx = schedule.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + offset
        guard schedule.indices.contains(target) else { return }
        schedule.swapAt(idx, target)
    }
    
    /// Sample service used by "Restore Church Sunday Template".
    public func buildDefaultSchedule() {
        var items: [ScheduleItem] = []
        
        items.append(ScheduleItem(
            title: "Welcome",
            subtitle: "Pre-service",
            type: .media,
            slides: [PresentationSlide(title: "Welcome", bodyText: "Welcome\nThe service will begin shortly")]
        ))
        
        for song in SongLibrary.shared.defaultSongs.prefix(2) {
            items.append(ScheduleItem.song(song))
        }
        
        let verses = BibleEngine.shared.fetchVerses(query: ScriptureQuery(book: "Genesis", chapter: 1, startVerse: 1, endVerse: 3))
        if let item = ScheduleItem.scripture(verses) {
            items.append(item)
        }
        
        items.append(ScheduleItem(
            title: "Sermon",
            subtitle: "Main points",
            type: .sermon,
            slides: ScheduleItem.slides(fromText: "Sermon title\n\nPoint 1\n\nPoint 2", titlePrefix: "Slide")
        ))
        
        loadSchedule(items)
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
    
    /// Puts a slide back exactly as it was, after a crash. An item that's still in the service
    /// order is used from there, so the arrow keys carry on through the service.
    func restoreLive(item saved: ScheduleItem, slideIndex: Int, startedAt: Date?, loopSeconds: Int?) {
        selectSlide(item: schedule.first { $0.id == saved.id } ?? saved, slideIndex: slideIndex)
        if activeItem?.id != saved.id { selectSlide(item: saved, slideIndex: slideIndex) }
        if let startedAt { activeSlideStartedAt = startedAt }
        if self.loopSeconds != loopSeconds { self.loopSeconds = loopSeconds }
    }

    public func nextSlide() {
        if let forward = slideForwarder { forward("slide.next"); return }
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
        if let forward = slideForwarder { forward("slide.prev"); return }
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
    
    /// Puts scripture live. `startIndex` picks which verse shows first, so the arrow keys
    /// can step through the rest of the passage.
    public func presentQuickScripture(verses: [ScriptureVerse], startIndex: Int = 0) {
        guard var item = ScheduleItem.scripture(verses) else { return }
        item.activeSlideIndex = max(0, min(startIndex, item.slides.count - 1))
        item.isLiveFOH = true
        item.isLiveStreamOverlay = true
        
        self.activeItem = item
        self.activeSlide = item.currentSlide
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
            self.lowerThirdTitle = slide.plainText
            self.lowerThirdSubtitle = item.title.replacingOccurrences(of: "Song: ", with: "")
        case .scripture:
            self.lowerThirdBadge = slide.title // e.g. "John 3:16"
            self.lowerThirdTitle = slide.plainText
            self.lowerThirdSubtitle = slide.footerText ?? "Holy Bible"
        case .sermon:
            self.lowerThirdBadge = slide.headerText ?? "SERMON"
            self.lowerThirdTitle = slide.plainText
            self.lowerThirdSubtitle = item.subtitle
        case .countdown, .media, .switcherCue:
            self.lowerThirdBadge = item.title
            self.lowerThirdTitle = slide.plainText
            self.lowerThirdSubtitle = slide.headerText ?? ""
        }
    }
}

/// What `FusionEngine.removeItem` deleted, so undo can restore it — including whether it was live.
public struct RemovedItemSnapshot: Sendable {
    public let item: ScheduleItem
    public let index: Int
    public let wasLive: Bool
    public let at: Date
}
