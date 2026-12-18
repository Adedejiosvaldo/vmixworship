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

    /// Types offered when creating an item by hand.
    public static let creatable: [ScheduleItemType] = [.song, .sermon, .media, .scripture]

    public var shortName: String {
        switch self {
        case .song: return "Song"
        case .scripture: return "Scripture"
        case .countdown: return "Countdown"
        case .media: return "Announcement"
        case .sermon: return "Sermon"
        case .switcherCue: return "Cue"
        }
    }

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

/// What fills the slide behind the text.
public enum SlideBackground: Codable, Hashable, Sendable {
    case motion(Int)            // SyntheticPatternType raw value
    case image(URL)
    case video(URL)
    case color(String)          // "#RRGGBB"
    /// An imported sermon slide (PDF/Keynote/PowerPoint page): shown whole, no dimming.
    case document(URL)
    /// A video that plays once with sound when the slide goes live (announcement videos).
    case feature(URL)
    /// Drawn art. The seed is saved with it, so it looks the same everywhere.
    case artwork(Artwork)

    public var label: String {
        switch self {
        case .motion(let index): return SyntheticPatternType(rawValue: index)?.title ?? "Motion"
        case .image(let url), .video(let url), .document(let url), .feature(let url):
            return url.deletingPathExtension().lastPathComponent
        case .color(let hex): return hex
        case .artwork(let art): return art.design.title
        }
    }
}

public enum SlideTextAlignment: String, Codable, CaseIterable, Sendable {
    case left, center, right

    var title: String { self == .left ? "Left" : (self == .right ? "Right" : "Centre") }
    var symbol: String { self == .left ? "text.alignleft" : (self == .right ? "text.alignright" : "text.aligncenter") }
    var text: TextAlignment { self == .left ? .leading : (self == .right ? .trailing : .center) }
    var frame: Alignment { self == .left ? .leading : (self == .right ? .trailing : .center) }
}

public enum SlideTextPosition: String, Codable, CaseIterable, Sendable {
    case top, middle, bottom

    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .top: return "align.vertical.top"
        case .middle: return "align.vertical.center"
        case .bottom: return "align.vertical.bottom"
        }
    }
}

/// Text appearance for a slide. Unset values fall back to the theme.
public struct SlideTextStyle: Codable, Hashable, Sendable {
    /// Font family name; nil uses the system rounded font.
    public var fontName: String?
    /// Multiplier on the automatic text size (1 = default).
    public var sizeScale: Double
    public var isBold: Bool
    /// nil = centred. Optional so files saved before these existed still open.
    private var alignment: SlideTextAlignment?
    private var position: SlideTextPosition?

    /// Stored only when it isn't the default, so an untouched style still equals an older one.
    public var horizontal: SlideTextAlignment {
        get { alignment ?? .center }
        set { alignment = newValue == .center ? nil : newValue }
    }
    public var vertical: SlideTextPosition {
        get { position ?? .middle }
        set { position = newValue == .middle ? nil : newValue }
    }

    public static let sizeRange = 0.5...2.5

    public init(fontName: String? = nil, sizeScale: Double = 1, isBold: Bool = true,
                horizontal: SlideTextAlignment = .center, vertical: SlideTextPosition = .middle) {
        self.fontName = fontName
        self.sizeScale = sizeScale
        self.isBold = isBold
        self.horizontal = horizontal
        self.vertical = vertical
    }

    /// Moves to the next 10% step, within `sizeRange`.
    public mutating func changeSize(by steps: Int) {
        let next = ((sizeScale * 10).rounded() + Double(steps)) / 10
        sizeScale = min(Self.sizeRange.upperBound, max(Self.sizeRange.lowerBound, next))
    }

    public static let standard = SlideTextStyle()
}

public struct PresentationSlide: Identifiable, Hashable, Sendable, Codable {
    public var id: UUID
    public var title: String // e.g. "Verse 1" or "John 3:16"
    public var bodyText: String
    public var headerText: String?
    public var footerText: String?
    /// nil = use the theme background.
    public var background: SlideBackground?
    /// nil = use the theme text style.
    public var textStyle: SlideTextStyle?
    /// When set, the slide shows a countdown of this many seconds from when it goes live.
    public var countdownSeconds: Int?
    /// When set, the countdown runs to this time of day instead (minutes after midnight).
    public var countdownToMinute: Int?

    /// A line holding only this, inside a slide's words, starts the second language.
    public static let languageBreak = "//"

    /// The words, and the second language if there is one.
    public var languages: (first: String, second: String?) {
        Self.splitLanguages(bodyText)
    }

    /// Both languages as plain lines, for places with no room to style them (stage, lower third).
    public var plainText: String {
        let parts = languages
        return parts.second.map { parts.first + "\n" + $0 } ?? parts.first
    }

    static func splitLanguages(_ text: String) -> (first: String, second: String?) {
        let lines = text.components(separatedBy: "\n")
        guard let index = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == languageBreak }) else {
            return (text, nil)
        }
        let first = lines[..<index].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        let second = lines[(index + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (first, second.isEmpty ? nil : second)
    }

    /// Seconds left on a countdown slide that went live at `since` (nil: not counting yet).
    public func countdownRemaining(since: Date?, now: Date = Date(), calendar: Calendar = .current) -> Int? {
        if let minute = countdownToMinute {
            let start = calendar.startOfDay(for: now)
            var target = start.addingTimeInterval(TimeInterval(minute * 60))
            // More than an hour past means tomorrow's: Saturday evening counts to Sunday morning,
            // and a 00:15 countdown started at 23:50 counts to 00:15.
            if now.timeIntervalSince(target) > 3600 { target = calendar.date(byAdding: .day, value: 1, to: target) ?? target }
            return max(0, Int(target.timeIntervalSince(now).rounded(.up)))
        }
        guard let total = countdownSeconds else { return nil }
        let elapsed = since.map { Int(now.timeIntervalSince($0)) } ?? 0
        return max(0, total - elapsed)
    }

    public var isCountdown: Bool { countdownSeconds != nil || countdownToMinute != nil }
    
    /// Anything that needs a readable background behind it.
    public var hasWords: Bool {
        isCountdown || [bodyText, headerText ?? "", footerText ?? ""].contains { !$0.isEmpty }
    }

    /// Imported pages and videos carry their content in the background, so they need no text.
    public var hasContent: Bool {
        if !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isCountdown { return true }
        switch background {
        case .document, .feature, .image, .video: return true
        default: return false
        }
    }

    public init(
        id: UUID = UUID(),
        title: String,
        bodyText: String,
        headerText: String? = nil,
        footerText: String? = nil,
        background: SlideBackground? = nil,
        textStyle: SlideTextStyle? = nil,
        countdownSeconds: Int? = nil,
        countdownToMinute: Int? = nil
    ) {
        self.id = id
        self.countdownToMinute = countdownToMinute
        self.title = title
        self.bodyText = bodyText
        self.headerText = headerText
        self.footerText = footerText
        self.background = background
        self.textStyle = textStyle
        self.countdownSeconds = countdownSeconds
    }

    /// A copy with a new identity, for "Duplicate slide".
    public func duplicated() -> PresentationSlide {
        var copy = self
        copy.id = UUID()
        return copy
    }
}

public struct ScheduleItem: Identifiable, Hashable, Sendable, Codable {
    public var id: UUID
    public var title: String
    public var subtitle: String
    public var type: ScheduleItemType
    public var slides: [PresentationSlide]
    public var activeSlideIndex: Int
    public var isLiveFOH: Bool // Active on physical sanctuary projector
    public var isLiveStreamOverlay: Bool // Active as the lower third overlay
    /// Announcement loop: when set, the item moves to its next slide by itself every this many
    /// seconds while it's live, starting again after the last.
    public var autoAdvanceSeconds: Int?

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

    /// A copy with new identities for the item and its slides, for "Duplicate".
    public func duplicated() -> ScheduleItem {
        var copy = self
        copy.id = UUID()
        copy.title = "\(title) (copy)"
        copy.slides = slides.map { $0.duplicated() }
        copy.activeSlideIndex = 0
        return copy
    }

    /// Splits text into slides: a blank line starts a new slide.
    /// Text-first composing: blank line = new slide. A block whose first line is
    /// "[Chorus]" (or a bare section name like "Verse 2" / "Bridge:") names that slide;
    /// unnamed slides are numbered "<prefix> n". Returns (label, body) pairs.
    public static func composedSections(from text: String, prefix: String) -> [(label: String, body: String)] {
        let blocks = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var result: [(String, String)] = []
        var pendingLabel: String?
        var unnamed = 0
        for block in blocks {
            var lines = block.components(separatedBy: "\n")
            var label: String? = pendingLabel
            pendingLabel = nil
            if let first = lines.first.map({ $0.trimmingCharacters(in: .whitespaces) }), let name = sectionLabel(first) {
                label = name
                lines.removeFirst()
            }
            let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if body.isEmpty {
                pendingLabel = label      // a label on its own names the next block
                continue
            }
            if label == nil {
                unnamed += 1
                label = "\(prefix) \(unnamed)"
            }
            result.append((label!, body))
        }
        return result
    }

    /// The inverse of `composedSections`: default-numbered slides are written without a label.
    public static func composedText(from slides: [PresentationSlide], prefix: String) -> String {
        // (A second language stays in the words, after its "//" line.)
        var unnamed = 0
        return slides.map { slide in
            let body = slide.bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
            if slide.title == "\(prefix) \(unnamed + 1)" {
                unnamed += 1
                return body
            }
            return "[\(slide.title)]\n\(body)"
        }.joined(separator: "\n\n")
    }

    /// "[Anything]" or a bare common section name, alone on its line.
    static func sectionLabel(_ line: String) -> String? {
        if line.hasPrefix("["), line.hasSuffix("]"), line.count > 2 {
            return String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        let pattern = #"^(Verse|Chorus|Pre-Chorus|Prechorus|Bridge|Intro|Outro|Tag|Ending|Refrain|Interlude|Vamp)(\s*\d+)?:?$"#
        guard line.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil else { return nil }
        return line.hasSuffix(":") ? String(line.dropLast()) : line
    }

    public static func slides(fromText text: String, titlePrefix: String) -> [PresentationSlide] {
        let blocks = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return blocks.enumerated().map { index, block in
            PresentationSlide(title: "\(titlePrefix) \(index + 1)", bodyText: block)
        }
    }
}

public extension ScheduleItem {
    /// One slide per song section.
    static func song(_ song: Song) -> ScheduleItem {
        ScheduleItem(
            title: song.title,
            subtitle: song.author,
            type: .song,
            slides: song.sections.map { section in
                PresentationSlide(
                    title: section.label,
                    bodyText: section.lyrics,
                    footerText: song.ccliNumber.isEmpty ? song.author : "\(song.author) • CCLI \(song.ccliNumber)"
                )
            }
        )
    }
    
    /// One slide per verse.
    static func scripture(_ verses: [ScriptureVerse]) -> ScheduleItem? {
        guard let first = verses.first else { return nil }
        return ScheduleItem(
            title: ScriptureVerse.citation(verses),
            subtitle: "\(verses.count) verse\(verses.count == 1 ? "" : "s") (\(first.translation.code))",
            type: .scripture,
            slides: verses.map { v in
                PresentationSlide(
                    title: "\(v.book) \(v.chapter):\(v.verse)",
                    bodyText: v.text,
                    headerText: "\(v.book) \(v.chapter):\(v.verse)",
                    // Added translations carry the copyright line their licence asks for.
                    footerText: v.translation.copyright.map { "\(v.translation.code) · \($0)" } ?? v.translation.code
                )
            }
        )
    }
}
