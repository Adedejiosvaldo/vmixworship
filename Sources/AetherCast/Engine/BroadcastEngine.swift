import Foundation
import AVFoundation
import AppKit
import SwiftUI
import VideoToolbox
import HaishinKit
import RTMPHaishinKit

// MARK: - Off-screen rendering flag

private struct OffscreenRenderKey: EnvironmentKey {
    static let defaultValue = false
}

public extension EnvironmentValues {
    /// True while a view is rendered into recording/stream frames rather than on screen.
    var isOffscreenRender: Bool {
        get { self[OffscreenRenderKey.self] }
        set { self[OffscreenRenderKey.self] = newValue }
    }
}

/// CoreMedia buffers are immutable once built; this lets them cross into the encoder/network actors.
struct MediaSample: @unchecked Sendable {
    let buffer: CMSampleBuffer
}

struct AudioSample: @unchecked Sendable {
    let buffer: AVAudioPCMBuffer
    let time: AVAudioTime
}

// MARK: - Broadcast Engine

/// Owns recording and live streaming of the Program output.
/// Frames come from rendering `ProgramOutputView`; audio comes from the default input device.
@MainActor
public final class BroadcastEngine: ObservableObject {
    public static let shared = BroadcastEngine()

    @Published public private(set) var isStreaming = false
    @Published public private(set) var isConnectingStream = false
    @Published public private(set) var isRecording = false
    @Published public private(set) var streamDurationSeconds = 0
    @Published public private(set) var recordDurationSeconds = 0
    @Published public private(set) var lastRecordingURL: URL?
    @Published public private(set) var cpuUsagePercent: Double = 0
    /// Shown to the operator when an output fails to start or drops.
    @Published public var lastError: String?

    // Persisted settings
    @Published public var selectedCodec: EncoderCodec { didSet { save(selectedCodec.rawValue, "codec") } }
    @Published public var selectedResolution: VideoResolution { didSet { save(selectedResolution.rawValue, "resolution") } }
    @Published public var targetFps: Int { didSet { save(targetFps, "fps") } }
    @Published public var targetBitrateKbps: Int { didSet { save(targetBitrateKbps, "bitrate") } }
    @Published public var streamPlatform: StreamPlatform { didSet { save(streamPlatform.rawValue, "platform") } }
    @Published public var serverURL: String { didSet { save(serverURL, "serverURL") } }
    /// Stored in the app's preferences (not the keychain) so ad-hoc signed builds don't trigger
    /// a keychain password prompt on every rebuild.
    @Published public var streamKey: String { didSet { save(streamKey, "streamKey") } }
    @Published public var recordingFolder: URL? { didSet { save(recordingFolder?.path, "recordingFolder") } }

    public static let supportedFrameRates = [24, 25, 30]

    public var canStream: Bool {
        !serverURL.trimmingCharacters(in: .whitespaces).isEmpty && !streamKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    public var formattedStreamTime: String { Self.format(streamDurationSeconds) }
    public var formattedRecordTime: String { Self.format(recordDurationSeconds) }

    private let defaults = UserDefaults.standard
    private var frameRenderer: ProgramFrameRenderer?
    private let audioCapture = AudioCapture()
    private var recorder: ProgramRecorder?
    private var streamer: LiveStreamer?
    private var clockTask: Task<Void, Never>?
    private var lastCPUSample: (cpu: Double, wall: Date)?

    public init() {
        let d = UserDefaults.standard
        selectedCodec = EncoderCodec(rawValue: d.string(forKey: "broadcast.codec") ?? "") ?? .h264Hardware
        selectedResolution = VideoResolution(rawValue: d.string(forKey: "broadcast.resolution") ?? "") ?? .r1080p
        let fps = d.integer(forKey: "broadcast.fps")
        targetFps = Self.supportedFrameRates.contains(fps) ? fps : 30
        let bitrate = d.integer(forKey: "broadcast.bitrate")
        targetBitrateKbps = bitrate > 0 ? bitrate : 6000
        let platform = StreamPlatform(rawValue: d.string(forKey: "broadcast.platform") ?? "") ?? .youtube
        streamPlatform = platform
        serverURL = d.string(forKey: "broadcast.serverURL") ?? platform.defaultServerURL
        streamKey = d.string(forKey: "broadcast.streamKey") ?? ""
        recordingFolder = d.string(forKey: "broadcast.recordingFolder").map { URL(fileURLWithPath: $0) }
        startClock()
    }

    // MARK: Recording

    /// Starts recording; asks for a folder first if none is set. Returns without recording if the user cancels.
    public func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            if recordingFolder == nil, chooseRecordingFolder() == nil { return }
            startRecording()
        }
    }

    @discardableResult
    public func chooseRecordingFolder() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose Folder"
        panel.message = "Choose where recordings are saved"
        panel.directoryURL = recordingFolder ?? FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        recordingFolder = url
        return url
    }

    private func startRecording() {
        guard let folder = recordingFolder else { return }
        guard FileManager.default.isWritableFile(atPath: folder.path) else {
            lastError = "Can't write to \(folder.path). Choose another recording folder in Settings → Recording."
            return
        }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH-mm-ss"
        let url = folder.appendingPathComponent("AetherCast \(formatter.string(from: Date())).mov")

        do {
            recorder = try ProgramRecorder(url: url, size: outputSize, fps: targetFps, codec: selectedCodec, bitrateKbps: targetBitrateKbps)
        } catch {
            lastError = "Recording couldn't start: \(error.localizedDescription)"
            return
        }
        recordDurationSeconds = 0
        isRecording = true
        lastRecordingURL = url
        updatePipeline()
    }

    private func stopRecording() {
        isRecording = false
        let finishing = recorder
        recorder = nil
        updatePipeline()
        finishing?.finish { [weak self] error in
            Task { @MainActor in
                if let error { self?.lastError = "Recording wasn't saved: \(error.localizedDescription)" }
            }
        }
    }

    public func revealLastRecording() {
        guard let url = lastRecordingURL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    // MARK: Streaming

    public func toggleStreaming() {
        if isStreaming || isConnectingStream {
            stopStreaming()
        } else {
            startStreaming()
        }
    }

    private func startStreaming() {
        guard canStream else {
            lastError = "Add your server URL and stream key in Settings → Streaming before going live."
            return
        }
        let streamer = LiveStreamer()
        self.streamer = streamer
        isConnectingStream = true
        let url = serverURL.trimmingCharacters(in: .whitespaces)
        let key = streamKey.trimmingCharacters(in: .whitespaces)
        let size = outputSize
        let fps = targetFps
        let bitrate = targetBitrateKbps
        Task {
            do {
                try await streamer.start(url: url, key: key, size: size, fps: fps, bitrateKbps: bitrate)
                guard self.streamer === streamer else { return } // stopped while connecting
                self.isConnectingStream = false
                self.isStreaming = true
                self.streamDurationSeconds = 0
                self.updatePipeline()
            } catch {
                guard self.streamer === streamer else { return }
                self.streamer = nil
                self.isConnectingStream = false
                self.lastError = "Couldn't go live: \(Self.describe(error)). Check the server URL and stream key."
                await streamer.stop()
            }
        }
    }

    private func stopStreaming() {
        let stopping = streamer
        streamer = nil
        isStreaming = false
        isConnectingStream = false
        updatePipeline()
        Task { await stopping?.stop() }
    }

    // MARK: Pipeline

    private var outputSize: CGSize {
        CGSize(width: selectedResolution.width, height: selectedResolution.height)
    }

    /// Runs the frame renderer and microphone only while at least one output is active.
    private func updatePipeline() {
        let active = isRecording || isStreaming
        if active, frameRenderer == nil {
            let renderer = ProgramFrameRenderer(appState: AppState.shared, size: outputSize, fps: targetFps)
            renderer.onFrame = { [weak self] sample in
                guard let self else { return }
                self.recorder?.append(video: sample)
                self.streamer?.append(video: sample)
            }
            renderer.start()
            frameRenderer = renderer
            audioCapture.onAudio = { [weak self] sample in
                Task { @MainActor in
                    self?.recorder?.append(audio: sample)
                    self?.streamer?.append(audio: sample)
                }
            }
            audioCapture.start()
        } else if !active, let renderer = frameRenderer {
            renderer.stop()
            frameRenderer = nil
            audioCapture.stop()
        }
    }

    private func startClock() {
        clockTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self else { return }
                if self.isStreaming { self.streamDurationSeconds += 1 }
                if self.isRecording { self.recordDurationSeconds += 1 }
                self.sampleCPU()
            }
        }
    }

    /// Process CPU time as a percentage of one core (same convention as Activity Monitor).
    private func sampleCPU() {
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let cpu = Double(usage.ru_utime.tv_sec + usage.ru_stime.tv_sec)
            + Double(usage.ru_utime.tv_usec + usage.ru_stime.tv_usec) / 1_000_000
        let now = Date()
        if let last = lastCPUSample {
            let wall = now.timeIntervalSince(last.wall)
            if wall > 0 { cpuUsagePercent = (cpu - last.cpu) / wall * 100 }
        }
        lastCPUSample = (cpu, now)
    }

    private func save(_ value: Any?, _ key: String) {
        defaults.set(value, forKey: "broadcast.\(key)")
    }

    private static func format(_ seconds: Int) -> String {
        String(format: "%02d:%02d:%02d", seconds / 3600, (seconds % 3600) / 60, seconds % 60)
    }

    private static func describe(_ error: Error) -> String {
        if let error = error as? RTMPConnection.Error {
            switch error {
            case .requestFailed(let response): return "server rejected the connection (\(response.status?.code ?? "unknown"))"
            case .unsupportedCommand: return "the server URL isn't a valid rtmp:// or rtmps:// address"
            default: return String(describing: error)
            }
        }
        if let error = error as? RTMPStream.Error {
            switch error {
            case .requestFailed(let response): return "server rejected the stream key (\(response.status?.code ?? "unknown"))"
            default: return String(describing: error)
            }
        }
        return error.localizedDescription
    }
}

// MARK: - Program frame renderer

/// Renders `ProgramOutputView` off-screen at a fixed frame rate and wraps each frame in a CMSampleBuffer.
@MainActor
final class ProgramFrameRenderer {
    var onFrame: ((MediaSample) -> Void)?

    private let renderer: ImageRenderer<AnyView>
    private let size: CGSize
    private let fps: Int
    private var task: Task<Void, Never>?
    private var pool: CVPixelBufferPool?
    private var formatDescription: CMVideoFormatDescription?

    init(appState: AppState, size: CGSize, fps: Int) {
        self.size = size
        self.fps = fps
        renderer = ImageRenderer(content: AnyView(
            ProgramOutputView(appState: appState)
                .frame(width: size.width, height: size.height)
                .environment(\.isOffscreenRender, true)
                .preferredColorScheme(.dark)
        ))
        renderer.scale = 1
        CVPixelBufferPoolCreate(nil, nil, [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: Int(size.width),
            kCVPixelBufferHeightKey: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ] as CFDictionary, &pool)
    }

    func start() {
        let interval = UInt64(1_000_000_000 / fps)
        task = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                let started = DispatchTime.now().uptimeNanoseconds
                self?.renderFrame()
                let elapsed = DispatchTime.now().uptimeNanoseconds - started
                try? await Task.sleep(nanoseconds: interval > elapsed ? interval - elapsed : 1_000_000)
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
    }

    private func renderFrame() {
        guard let image = renderer.cgImage, let pool else { return }
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess, let pixelBuffer else { return }

        CVPixelBufferLockBaseAddress(pixelBuffer, [])
        let context = CGContext(
            data: CVPixelBufferGetBaseAddress(pixelBuffer),
            width: Int(size.width),
            height: Int(size.height),
            bitsPerComponent: 8,
            bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer),
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue
        )
        context?.draw(image, in: CGRect(origin: .zero, size: size))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, [])

        if formatDescription == nil {
            CMVideoFormatDescriptionCreateForImageBuffer(allocator: nil, imageBuffer: pixelBuffer, formatDescriptionOut: &formatDescription)
        }
        guard let formatDescription else { return }
        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(fps)),
            presentationTimeStamp: CMClockGetTime(CMClockGetHostTimeClock()),
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        CMSampleBufferCreateReadyWithImageBuffer(
            allocator: nil,
            imageBuffer: pixelBuffer,
            formatDescription: formatDescription,
            sampleTiming: &timing,
            sampleBufferOut: &sampleBuffer
        )
        if let sampleBuffer { onFrame?(MediaSample(buffer: sampleBuffer)) }
    }
}

// MARK: - Microphone capture

/// Captures the default audio input device. Recording/streaming continue without audio if access is denied.
final class AudioCapture: @unchecked Sendable {
    var onAudio: (@Sendable (AudioSample) -> Void)?
    private var engine: AVAudioEngine?

    func start() {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            guard granted else { return }
            DispatchQueue.main.async { self?.startEngine() }
        }
    }

    private func startEngine() {
        guard engine == nil else { return }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, time in
            self?.onAudio?(AudioSample(buffer: buffer, time: time))
        }
        do {
            try engine.start()
            self.engine = engine
        } catch {
            input.removeTap(onBus: 0)
        }
    }

    func stop() {
        DispatchQueue.main.async { [weak self] in
            self?.engine?.inputNode.removeTap(onBus: 0)
            self?.engine?.stop()
            self?.engine = nil
        }
    }
}

// MARK: - File recorder

/// Writes Program video and microphone audio to a QuickTime movie.
final class ProgramRecorder: @unchecked Sendable {
    private let writer: AVAssetWriter
    private let videoInput: AVAssetWriterInput
    private var audioInput: AVAssetWriterInput?
    private let queue = DispatchQueue(label: "aethercast.recorder")
    private var sessionStart: CMTime?
    private var firstVideoTime: CMTime?
    private var isFinishing = false

    init(url: URL, size: CGSize, fps: Int, codec: EncoderCodec, bitrateKbps: Int) throws {
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        var settings: [String: Any] = [
            AVVideoWidthKey: Int(size.width),
            AVVideoHeightKey: Int(size.height)
        ]
        switch codec {
        case .h264Hardware:
            settings[AVVideoCodecKey] = AVVideoCodecType.h264
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: bitrateKbps * 1000 * 2, // recordings get double the stream bitrate
                AVVideoExpectedSourceFrameRateKey: fps,
                AVVideoMaxKeyFrameIntervalKey: fps * 2
            ]
        case .hevcHardware:
            settings[AVVideoCodecKey] = AVVideoCodecType.hevc
            settings[AVVideoCompressionPropertiesKey] = [
                AVVideoAverageBitRateKey: bitrateKbps * 1000 * 2,
                AVVideoExpectedSourceFrameRateKey: fps
            ]
        case .proRes422:
            settings[AVVideoCodecKey] = AVVideoCodecType.proRes422
        }
        videoInput = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        videoInput.expectsMediaDataInRealTime = true
        guard writer.canAdd(videoInput) else { throw RecorderError.unsupportedSettings }
        writer.add(videoInput)
    }

    enum RecorderError: LocalizedError {
        case unsupportedSettings
        var errorDescription: String? { "these video settings aren't supported for recording" }
    }

    func append(video sample: MediaSample) {
        queue.async { [self] in
            guard !isFinishing else { return }
            let pts = CMSampleBufferGetPresentationTimeStamp(sample.buffer)
            if sessionStart == nil {
                // Tracks can't be added once writing starts, so wait for the first audio buffer
                // (which adds the audio track). Without a microphone, start video-only after 1 s.
                guard writer.status == .unknown else { return }
                let firstFrame = firstVideoTime ?? pts
                firstVideoTime = firstFrame
                guard audioInput != nil || CMTimeGetSeconds(pts - firstFrame) >= 1 else { return }
                writer.startWriting()
                writer.startSession(atSourceTime: pts)
                sessionStart = pts
            }
            if writer.status == .writing, videoInput.isReadyForMoreMediaData {
                videoInput.append(sample.buffer)
            }
        }
    }

    func append(audio sample: AudioSample) {
        queue.async { [self] in
            guard !isFinishing else { return }
            if audioInput == nil, writer.status == .unknown {
                let format = sample.buffer.format
                let input = AVAssetWriterInput(mediaType: .audio, outputSettings: [
                    AVFormatIDKey: kAudioFormatMPEG4AAC,
                    AVSampleRateKey: format.sampleRate,
                    AVNumberOfChannelsKey: min(2, Int(format.channelCount)),
                    AVEncoderBitRateKey: 160_000
                ])
                input.expectsMediaDataInRealTime = true
                if writer.canAdd(input) {
                    writer.add(input)
                    audioInput = input
                }
            }
            guard let audioInput, let start = sessionStart, writer.status == .writing else { return }
            let pts = CMClockMakeHostTimeFromSystemUnits(sample.time.hostTime)
            guard pts >= start, audioInput.isReadyForMoreMediaData,
                  let buffer = Self.makeSampleBuffer(sample.buffer, pts: pts) else { return }
            audioInput.append(buffer)
        }
    }

    func finish(completion: @escaping @Sendable (Error?) -> Void) {
        queue.async { [self] in
            isFinishing = true
            guard writer.status == .writing else {
                writer.cancelWriting()
                completion(writer.error ?? RecorderError.unsupportedSettings)
                return
            }
            videoInput.markAsFinished()
            audioInput?.markAsFinished()
            // Read the writer through self (@unchecked Sendable) rather than capturing it directly.
            writer.finishWriting { [self] in
                completion(writer.status == .completed ? nil : writer.error)
            }
        }
    }

    private static func makeSampleBuffer(_ buffer: AVAudioPCMBuffer, pts: CMTime) -> CMSampleBuffer? {
        var format: CMAudioFormatDescription?
        guard CMAudioFormatDescriptionCreate(
            allocator: nil, asbd: buffer.format.streamDescription, layoutSize: 0, layout: nil,
            magicCookieSize: 0, magicCookie: nil, extensions: nil, formatDescriptionOut: &format
        ) == noErr, let format else { return nil }

        var timing = CMSampleTimingInfo(
            duration: CMTime(value: 1, timescale: CMTimeScale(buffer.format.sampleRate)),
            presentationTimeStamp: pts,
            decodeTimeStamp: .invalid
        )
        var sampleBuffer: CMSampleBuffer?
        guard CMSampleBufferCreate(
            allocator: nil, dataBuffer: nil, dataReady: false, makeDataReadyCallback: nil, refcon: nil,
            formatDescription: format, sampleCount: CMItemCount(buffer.frameLength),
            sampleTimingEntryCount: 1, sampleTimingArray: &timing,
            sampleSizeEntryCount: 0, sampleSizeArray: nil, sampleBufferOut: &sampleBuffer
        ) == noErr, let sampleBuffer else { return nil }

        guard CMSampleBufferSetDataBufferFromAudioBufferList(
            sampleBuffer, blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: 0, bufferList: buffer.audioBufferList
        ) == noErr else { return nil }
        return sampleBuffer
    }
}

// MARK: - RTMP streamer

/// Publishes Program video/audio to an RTMP(S) server via HaishinKit, which handles H.264/AAC encoding.
final class LiveStreamer: @unchecked Sendable {
    private let connection = RTMPConnection()
    private let stream: RTMPStream

    init() {
        stream = RTMPStream(connection: connection)
    }

    func start(url: String, key: String, size: CGSize, fps: Int, bitrateKbps: Int) async throws {
        try await stream.setVideoSettings(VideoCodecSettings(
            videoSize: size,
            bitRate: bitrateKbps * 1000,
            profileLevel: kVTProfileLevel_H264_High_AutoLevel as String,
            maxKeyFrameIntervalDuration: 2,
            expectedFrameRate: Double(fps)
        ))
        try await stream.setAudioSettings(AudioCodecSettings(bitRate: 128_000))
        _ = try await connection.connect(url)
        _ = try await stream.publish(key)
    }

    func append(video sample: MediaSample) {
        Task { await stream.append(sample.buffer) }
    }

    func append(audio sample: AudioSample) {
        Task { await stream.append(sample.buffer, when: sample.time) }
    }

    func stop() async {
        _ = try? await stream.close()
        try? await connection.close()
    }
}
