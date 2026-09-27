import Foundation
import SwiftUI

public enum InputType: String, CaseIterable, Identifiable, Codable, Sendable {
    case camera = "Camera / Capture Card"
    case screen = "Screen / Window Share"
    case presentation = "Worship Presentation (EasyWorship)"
    case media = "Video / Media Clip"
    case motionLoop = "Motion Background Generator"
    case colorBars = "SMPTE Color Bars & Tone"
    case solidColor = "Solid Color Matte"
    
    public var id: String { rawValue }
    
    public var iconName: String {
        switch self {
        case .camera: return "video.fill"
        case .screen: return "display"
        case .presentation: return "book.closed.fill"
        case .media: return "film.fill"
        case .motionLoop: return "sparkles"
        case .colorBars: return "paintpalette.fill"
        case .solidColor: return "circle.fill"
        }
    }
}

public enum TallyState: String, CaseIterable, Codable, Sendable {
    case program // Red - On Air
    case preview // Green - Cued
    case overlay // Amber - Active on DSK
    case off     // Grey - Inactive
    
    public var color: Color {
        switch self {
        case .program: return Color(red: 1.0, green: 0.2, blue: 0.25)
        case .preview: return Color(red: 0.1, green: 0.85, blue: 0.45)
        case .overlay: return Color(red: 1.0, green: 0.65, blue: 0.0)
        case .off: return Color(white: 0.25)
        }
    }
    
    public var label: String {
        switch self {
        case .program: return "PGM"
        case .preview: return "PRV"
        case .overlay: return "DSK"
        case .off: return "IDLE"
        }
    }
}

public struct VideoInput: Identifiable, Hashable, Sendable {
    public let id: UUID
    public var channelIndex: Int // 1-8 for quick shortcuts
    public var name: String
    public var type: InputType
    public var resolution: CGSize
    public var fps: Double
    public var hasAudio: Bool
    public var isMuted: Bool
    public var audioLevel: Float // 0.0 to 1.0 for live VU display
    public var motionSpeed: Double
    public var motionSeed: Int
    public var isPlaying: Bool
    
    public init(
        id: UUID = UUID(),
        channelIndex: Int,
        name: String,
        type: InputType,
        resolution: CGSize = CGSize(width: 1920, height: 1080),
        fps: Double = 60.0,
        hasAudio: Bool = true,
        isMuted: Bool = false,
        audioLevel: Float = 0.0,
        motionSpeed: Double = 1.0,
        motionSeed: Int = 0,
        isPlaying: Bool = true
    ) {
        self.id = id
        self.channelIndex = channelIndex
        self.name = name
        self.type = type
        self.resolution = resolution
        self.fps = fps
        self.hasAudio = hasAudio
        self.isMuted = isMuted
        self.audioLevel = audioLevel
        self.motionSpeed = motionSpeed
        self.motionSeed = motionSeed
        self.isPlaying = isPlaying
    }
}
