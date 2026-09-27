import Foundation
import VideoToolbox
import SwiftUI

@MainActor
public final class VideoToolboxEngine: ObservableObject {
    public static let shared = VideoToolboxEngine()
    
    @Published public var isStreaming: Bool = false
    @Published public var isRecording: Bool = false
    @Published public var telemetry = BroadcastTelemetry()
    
    // Encoder settings
    @Published public var selectedCodec: EncoderCodec = .h264Hardware
    @Published public var selectedResolution: VideoResolution = .r1080p
    @Published public var targetFps: Int = 60
    @Published public var targetBitrateKbps: Int = 6000
    @Published public var streamPlatform: StreamPlatform = .youtube
    @Published public var serverURL: String = "rtmps://a.rtmps.youtube.com/live2"
    @Published public var streamKey: String = "••••••••••••••••"
    @Published public var recordingFilePath: String = "~/Movies/AetherCast_Recordings"
    
    private var telemetryTask: Task<Void, Never>?
    
    public init() {
        startTelemetryLoop()
    }
    
    public func toggleStreaming() {
        isStreaming.toggle()
        if isStreaming {
            telemetry.streamDurationSeconds = 0
            telemetry.droppedFrames = 0
        }
    }
    
    public func toggleRecording() {
        isRecording.toggle()
        if isRecording {
            telemetry.recordDurationSeconds = 0
        }
    }
    
    private func startTelemetryLoop() {
        telemetryTask?.cancel()
        telemetryTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000) // 1 second
                guard let self = self else { break }
                self.updateTelemetry()
            }
        }
    }
    
    private func updateTelemetry() {
        if isStreaming {
            telemetry.streamDurationSeconds += 1
            let jitter = Int.random(in: -45...45)
            telemetry.liveBitrateKbps = targetBitrateKbps + jitter
            
            if Int.random(in: 0...200) == 42 {
                telemetry.droppedFrames += 1
            }
        }
        
        if isRecording {
            telemetry.recordDurationSeconds += 1
        }
        
        let baseCpu = 11.5 + (isStreaming ? 3.2 : 0.0) + (isRecording ? 2.1 : 0.0)
        let noise = Double.random(in: -0.8...0.8)
        telemetry.cpuUsagePercent = max(5.0, min(100.0, baseCpu + noise))
        telemetry.gpuUsagePercent = max(8.0, min(100.0, 16.0 + (isStreaming ? 4.0 : 0.0) + noise * 1.5))
        telemetry.memoryUsageMB = 380.0 + Double(telemetry.streamDurationSeconds / 10)
    }
}
