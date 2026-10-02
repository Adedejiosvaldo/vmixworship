import Foundation

public enum VideoResolution: String, CaseIterable, Identifiable, Codable, Sendable {
    case r1080p = "1080p Full HD (1920x1080)"
    case r720p = "720p HD (1280x720)"
    case r4K = "4K Ultra HD (3840x2160)"
    
    public var id: String { rawValue }
    
    public var width: Int {
        switch self {
        case .r1080p: return 1920
        case .r720p: return 1280
        case .r4K: return 3840
        }
    }
    
    public var height: Int {
        switch self {
        case .r1080p: return 1080
        case .r720p: return 720
        case .r4K: return 2160
        }
    }
}

public enum EncoderCodec: String, CaseIterable, Identifiable, Codable, Sendable {
    case h264Hardware = "Apple Silicon Hardware H.264"
    case hevcHardware = "Apple Silicon Hardware HEVC (H.265)"
    case proRes422 = "Apple ProRes 422 (Broadcast Master)"
    
    public var id: String { rawValue }
}

public enum StreamPlatform: String, CaseIterable, Identifiable, Codable, Sendable {
    case youtube = "YouTube Live"
    case facebook = "Facebook Live"
    case twitch = "Twitch"
    case customRTMP = "Custom RTMP / RTMPS"
    
    public var id: String { rawValue }
    
    public var defaultServerURL: String {
        switch self {
        case .youtube: return "rtmps://a.rtmps.youtube.com/live2"
        case .facebook: return "rtmps://live-api-s.facebook.com:443/rtmp/"
        case .twitch: return "rtmp://live.twitch.tv/app/"
        case .customRTMP: return ""
        }
    }
}
