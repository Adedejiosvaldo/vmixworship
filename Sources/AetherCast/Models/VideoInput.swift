import Foundation
import SwiftUI

public enum InputType: String, CaseIterable, Identifiable, Codable, Sendable {
    case camera = "Camera / Capture Card"
    case videoFile = "Video File Player (MP4 / MOV)"
    case screen = "Screen / Window Share"
    // Raw values are saved in setup files; change `title` for display, not these.
    case presentation = "Worship Presentation (EasyWorship)"
    case motionLoop = "Motion Background Generator"
    case colorBars = "SMPTE Color Bars & Tone"
    case countdown = "Service Countdown Timer"
    case solidColor = "Solid Color Matte"
    case image = "Still Image"
    case webUrl = "Web / YouTube Stream"
    case ndi = "NDI Network Source"
    
    public var id: String { rawValue }
    
    /// Label shown in the UI. The raw value is stored in setup files, so it stays unchanged.
    public var title: String {
        switch self {
        case .presentation: return "Presentation Slides"
        case .webUrl: return "YouTube / Web Stream"
        case .ndi: return "NDI Source"
        default: return rawValue
        }
    }
    
    public var iconName: String {
        switch self {
        case .camera: return "video.fill"
        case .videoFile: return "play.rectangle.fill"
        case .screen: return "display"
        case .presentation: return "book.closed.fill"
        case .motionLoop: return "sparkles"
        case .colorBars: return "paintpalette.fill"
        case .countdown: return "timer"
        case .solidColor: return "circle.fill"
        case .image: return "photo"
        case .webUrl: return "play.tv.fill"
        case .ndi: return "network"
        }
    }
}

public enum TallyState: String, CaseIterable, Codable, Sendable {
    case program // Red - On Air
    case preview // Green - Cued
    case overlay // Amber - Active in an overlay
    case off     // Grey - Inactive
    
    public var color: Color {
        switch self {
        case .program: return BroadcastColors.programRed
        case .preview: return BroadcastColors.previewGreen
        case .overlay: return BroadcastColors.overlayAmber
        case .off: return Color.white.opacity(0.2)
        }
    }
    
    public var label: String {
        switch self {
        case .program: return "PGM"
        case .preview: return "PRV"
        case .overlay: return "OVERLAY"
        case .off: return "IDLE"
        }
    }
}

public enum AspectRatioMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case fit = "Fit (16:9 Letterbox)"
    case fill = "Fill (Crop to Screen)"
    case stretch = "Stretch"
    
    public var id: String { rawValue }
}

public struct VideoInput: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var channelIndex: Int // 1-8 for quick shortcuts
    public var name: String
    public var type: InputType
    public var resolution: CGSize
    public var fps: Double
    public var hasAudio: Bool
    public var isMuted: Bool
    public var audioLevel: Float
    public var motionSpeed: Double
    public var motionSeed: Int
    public var isPlaying: Bool
    public var isLooping: Bool
    public var fileURL: URL?
    public var webURLString: String?
    /// Camera `uniqueID`, "display:<id>" for screen capture, or the NDI source name. Optional so older setup files still load.
    public var deviceID: String?
    
    // Color & Transform Adjustments
    public var brightness: Double
    public var contrast: Double
    public var saturation: Double
    public var aspectRatioMode: AspectRatioMode
    public var zoom: Double
    public var panX: Double
    public var panY: Double
    
    // Audio & Routing
    public var audioGain: Float
    public var audioFollowVideo: Bool
    public var isChromaKeyEnabled: Bool
    
    public var youtubeVideoId: String? {
        guard let url = webURLString else { return nil }
        return YouTubeURLParser.extractVideoId(from: url)
    }
    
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
        isPlaying: Bool = true,
        isLooping: Bool = true,
        fileURL: URL? = nil,
        webURLString: String? = nil,
        deviceID: String? = nil,
        brightness: Double = 0.0,
        contrast: Double = 1.0,
        saturation: Double = 1.0,
        aspectRatioMode: AspectRatioMode = .fit,
        zoom: Double = 1.0,
        panX: Double = 0.0,
        panY: Double = 0.0,
        audioGain: Float = 0.0,
        audioFollowVideo: Bool = false,
        isChromaKeyEnabled: Bool = false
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
        self.isLooping = isLooping
        self.fileURL = fileURL
        self.webURLString = webURLString
        self.deviceID = deviceID
        self.brightness = brightness
        self.contrast = contrast
        self.saturation = saturation
        self.aspectRatioMode = aspectRatioMode
        self.zoom = zoom
        self.panX = panX
        self.panY = panY
        self.audioGain = audioGain
        self.audioFollowVideo = audioFollowVideo
        self.isChromaKeyEnabled = isChromaKeyEnabled
    }
}
