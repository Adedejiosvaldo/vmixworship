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
    case srt = "SRT (Secure Reliable Transport)"
    
    public var id: String { rawValue }
    
    public var defaultServerURL: String {
        switch self {
        case .youtube: return "rtmps://a.rtmps.youtube.com/live2"
        case .facebook: return "rtmps://live-api-s.facebook.com:443/rtmp/"
        case .twitch: return "rtmp://live.twitch.tv/app/"
        case .customRTMP: return "rtmp://localhost/live"
        case .srt: return "srt://127.0.0.1:9000"
        }
    }
}

public struct BroadcastTelemetry: Sendable {
    public var cpuUsagePercent: Double
    public var gpuUsagePercent: Double
    public var memoryUsageMB: Double
    public var metalFps: Double
    public var liveBitrateKbps: Int
    public var droppedFrames: Int
    public var streamDurationSeconds: Int
    public var recordDurationSeconds: Int
    
    public init(
        cpuUsagePercent: Double = 12.4,
        gpuUsagePercent: Double = 18.2,
        memoryUsageMB: Double = 412.0,
        metalFps: Double = 60.0,
        liveBitrateKbps: Int = 6000,
        droppedFrames: Int = 0,
        streamDurationSeconds: Int = 0,
        recordDurationSeconds: Int = 0
    ) {
        self.cpuUsagePercent = cpuUsagePercent
        self.gpuUsagePercent = gpuUsagePercent
        self.memoryUsageMB = memoryUsageMB
        self.metalFps = metalFps
        self.liveBitrateKbps = liveBitrateKbps
        self.droppedFrames = droppedFrames
        self.streamDurationSeconds = streamDurationSeconds
        self.recordDurationSeconds = recordDurationSeconds
    }
    
    public var formattedStreamTime: String {
        let h = streamDurationSeconds / 3600
        let m = (streamDurationSeconds % 3600) / 60
        let s = streamDurationSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
    
    public var formattedRecordTime: String {
        let h = recordDurationSeconds / 3600
        let m = (recordDurationSeconds % 3600) / 60
        let s = recordDurationSeconds % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }
}
