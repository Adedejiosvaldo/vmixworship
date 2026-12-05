import SwiftUI

/// Content types and transport keys, drawn with Apple's SF Symbols so they match the
/// system font in weight and size. (The name is kept so call sites read the same.)
public enum AetherGlyph: String, CaseIterable, Sendable {
    case song, scripture, slides, camera, screen, media, lowerThird, stage, projector
    case cue, live, cut, fadeToBlack, auto, add

    public var symbolName: String {
        switch self {
        case .song: return "music.note"
        case .scripture: return "book"
        case .slides: return "rectangle.on.rectangle"
        case .camera: return "video"
        case .screen: return "display"
        case .media: return "photo"
        case .lowerThird: return "rectangle.bottomthird.inset.filled"
        case .stage: return "tv"
        case .projector: return "videoprojector"
        case .cue: return "eye"
        case .live: return "dot.radiowaves.left.and.right"
        case .cut: return "scissors"
        case .fadeToBlack: return "circle.lefthalf.filled"
        case .auto: return "arrow.left.arrow.right"
        case .add: return "plus"
        }
    }
}

public struct AetherIcon: View {
    public let glyph: AetherGlyph
    public var size: CGFloat

    public init(_ glyph: AetherGlyph, size: CGFloat = 14, weight: CGFloat = 1.4) {
        self.glyph = glyph
        self.size = size
    }

    public var body: some View {
        Image(systemName: glyph.symbolName)
            .font(.system(size: size * 0.92, weight: .regular))
            .frame(width: size + 2, height: size)
            .accessibilityHidden(true)
    }
}

public extension ScheduleItemType {
    var glyph: AetherGlyph {
        switch self {
        case .song: return .song
        case .scripture: return .scripture
        case .sermon: return .slides
        case .media: return .media
        case .countdown, .switcherCue: return .slides
        }
    }
}
