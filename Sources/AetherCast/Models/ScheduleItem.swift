import Foundation
import SwiftUI

public enum ScheduleItemType: String, CaseIterable, Identifiable, Codable, Sendable {
    case song = "Worship Song"
    case scripture = "Scripture Reading"
    case countdown = "Countdown Timer"
    case media = "Video / Announcement"
    case sermon = "Sermon Presentation"
    case switcherCue = "Switcher Action Cue"
    
    public var id: String { rawValue }
    
    public var iconName: String {
        switch self {
        case .song: return "music.note"
        case .scripture: return "book.closed"
        case .countdown: return "timer"
        case .media: return "play.rectangle"
        case .sermon: return "person.wave.2"
        case .switcherCue: return "slider.horizontal.3"
        }
    }
}

public struct PresentationSlide: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String // e.g. "Verse 1" or "John 3:16"
    public var bodyText: String
    public var headerText: String?
    public var footerText: String?
    public var backgroundMotionIndex: Int
    
    public init(
        id: UUID = UUID(),
        title: String,
        bodyText: String,
        headerText: String? = nil,
        footerText: String? = nil,
        backgroundMotionIndex: Int = 0
    ) {
        self.id = id
        self.title = title
        self.bodyText = bodyText
        self.headerText = headerText
        self.footerText = footerText
        self.backgroundMotionIndex = backgroundMotionIndex
    }
}

public struct ScheduleItem: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var title: String
    public var subtitle: String
    public var type: ScheduleItemType
    public var slides: [PresentationSlide]
    public var activeSlideIndex: Int
    public var isLiveFOH: Bool // Active on physical sanctuary projector
    public var isLiveStreamOverlay: Bool // Active as lower third on DSK 1
    
    public init(
        id: UUID = UUID(),
        title: String,
        subtitle: String,
        type: ScheduleItemType,
        slides: [PresentationSlide],
        activeSlideIndex: Int = 0,
        isLiveFOH: Bool = false,
        isLiveStreamOverlay: Bool = false
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.type = type
        self.slides = slides
        self.activeSlideIndex = activeSlideIndex
        self.isLiveFOH = isLiveFOH
        self.isLiveStreamOverlay = isLiveStreamOverlay
    }
    
    public var currentSlide: PresentationSlide? {
        guard activeSlideIndex >= 0 && activeSlideIndex < slides.count else { return nil }
        return slides[activeSlideIndex]
    }
    
    public var nextSlide: PresentationSlide? {
        let nextIdx = activeSlideIndex + 1
        guard nextIdx >= 0 && nextIdx < slides.count else { return nil }
        return slides[nextIdx]
    }
}
