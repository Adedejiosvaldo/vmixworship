import Foundation
import Combine
import AVFoundation
import AppKit
import SwiftUI
import VideoToolbox
import HaishinKit
import RTMPHaishinKit
import SRTHaishinKit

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
    /// Lowers the stream's quality when the internet slows down, and raises it again after.
    @Published public var automaticQuality: Bool { didSet { save(automaticQuality, "automaticQuality") } }
    /// Where the stream goes; every enabled destination gets the same Program at once. Stored in
    /// the app's preferences (not the keychain) so ad-hoc signed builds don't prompt on every rebuild.
    @Published public var destinations: [StreamDestination] { didSet { saveDestinations() } }
    /// One per destination while the stream is on.
    @Published public private(set) var sessions: [StreamSession] = []
    /// The stream is on, but at least one destination is waiting to reconnect.
    @Published public private(set) var isReconnecting = false
    /// The operator pressed Stream and hasn't stopped it.
    private var wantsStream = false
    private var sessionWatch: AnyCancellable?
    @Published public var recordingFolder: URL? { didSet { save(recordingFolder?.path, "recordingFolder") } }

    public static let supportedFrameRates = [24, 25, 30]

    public var canStream: Bool { !readyDestinations.isEmpty }
    /// Stream was pressed and not stopped, whatever each destination is doing.
    public var isStreamOn: Bool { wantsStream }
    public var readyDestinations: [StreamDestination] { destinations.filter { $0.isEnabled && $0.isComplete } }

    /// For the top bar: "On Air 00:10:02", or what's wrong while reconnecting.
    public var streamButtonTitle: String {
        if isConnectingStream { return "Connecting…" }
        if isReconnecting {
            let waiting = sessions.filter { if case .reconnecting = $0.state { return true } else { return false } }
            let live = sessions.filter { $0.state == .live }
            return live.isEmpty ? "Reconnecting…" : "On Air, \(waiting.count) reconnecting"
        }
        guard isStreaming else { return "Stream" }
        return "On Air \(formattedStreamTime)" + (streamHealth == .good ? "" : " · \(streamHealth.title)")
    }

    /// The worst of the destinations that are live.
    public var streamHealth: StreamHealth {
        let live = sessions.filter { $0.state == .live }.map(\.health)
        return live.contains(.struggling) ? .struggling : live.contains(.weak) ? .weak : .good
    }

    public var formattedStreamTime: String { Self.format(streamDurationSeconds) }
    public var formattedRecordTime: String { Self.format(recordDurationSeconds) }

    private let defaults = UserDefaults.standard
    private var compositor: ProgramCompositor?
    private var ndiObserver: AnyCancellable?
    /// Program is sent as an NDI source while this is on (Settings → Displays).
    @Published public private(set) var isNDIOutputRunning = false
    private var recorder: ProgramRecorder? { didSet { sinks.set(recorder: recorder) } }
    /// Tests swap in a fake connection.
    var makeTransport: (StreamProtocol) -> any StreamTransport = { kind in
        kind == .srt ? SRTTransport() : RTMPTransport()
    }
    /// Thread-safe view of the active outputs for the compositor and audio threads.
    private let sinks = OutputSinks()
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
        automaticQuality = d.object(forKey: "broadcast.automaticQuality") as? Bool ?? true
        destinations = Self.loadDestinations(d)
        recordingFolder = d.string(forKey: "broadcast.recordingFolder").map { URL(fileURLWithPath: $0) }
        startClock()
        ndiObserver = OutputRoutingManager.shared.$isNDIOutputActive
            .combineLatest(OutputRoutingManager.shared.$ndiChannelName)
            .dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self else { return }
                // Restart the sender so a new name takes effect.
                self.sinks.set(ndi: nil)
                self.isNDIOutputRunning = false
                self.updatePipeline()
            }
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
        if wantsStream {
            stopStreaming()
        } else {
            startStreaming()
        }
    }

    private func startStreaming() {
        let ready = readyDestinations
        guard !ready.isEmpty else {
            lastError = destinations.isEmpty
                ? "Add where to stream in Settings → Streaming before going live."
                : "Finish setting up a destination in Settings → Streaming before going live."
            return
        }
        let sinks = self.sinks
        let settings = StreamSettings(size: outputSize, fps: targetFps, bitrateKbps: targetBitrateKbps, automaticQuality: automaticQuality)
        sessions = ready.map { destination in
            StreamSession(destination: destination, makeTransport: makeTransport,
                          attach: { sinks.add(streamer: $0) }, detach: { sinks.remove(streamer: $0) })
        }
        wantsStream = true
        streamDurationSeconds = 0
        sessionWatch = Publishers.MergeMany(sessions.flatMap { [$0.$state.map { _ in () }.eraseToAnyPublisher(), $0.$health.dropFirst().map { _ in () }.eraseToAnyPublisher()] })
            .receive(on: RunLoop.main)
            .sink { [weak self] in self?.sessionsChanged() }
        sessions.forEach { $0.start(settings) }
        sessionsChanged()
        updatePipeline()
    }

    private func stopStreaming() {
        wantsStream = false
        sessions.forEach { $0.stop() }
        sessionsChanged()
        updatePipeline()
    }

    /// Works out the overall state from each destination's.
    private func sessionsChanged() {
        guard wantsStream else {
            isStreaming = false
            isConnectingStream = false
            isReconnecting = false
            return
        }
        let states = sessions.map(\.state)
        let failures = sessions.compactMap { session -> String? in
            if case .failed(let message) = session.state { return "\(session.destination.name): \(message)" }
            return nil
        }
        if failures.count == sessions.count {
            // Nothing connected: stop, and say why.
            wantsStream = false
            sessionWatch = nil
            isStreaming = false
            isConnectingStream = false
            isReconnecting = false
            lastError = "Couldn't go live. " + failures.joined(separator: " ") + " Check the server address and stream key."
            updatePipeline()
            return
        }
        if !failures.isEmpty, failures.count != reportedFailures {
            lastError = "Some destinations aren't live. " + failures.joined(separator: " ")
        }
        reportedFailures = failures.count
        let live = states.contains(.live)
        let reconnecting = states.contains { if case .reconnecting = $0 { return true } else { return false } }
        isConnectingStream = !live && !reconnecting && states.contains(.connecting)
        isStreaming = !isConnectingStream
        isReconnecting = reconnecting
        updatePipeline()
    }
    private var reportedFailures = 0

    static func loadDestinationsForTesting(_ d: UserDefaults) -> [StreamDestination] { loadDestinations(d) }

    private static func loadDestinations(_ d: UserDefaults) -> [StreamDestination] {
        if let data = d.data(forKey: "broadcast.destinations"),
           let saved = try? JSONDecoder().decode([StreamDestination].self, from: data) {
            return saved
        }
        // Settings from before destinations: one platform, server and key.
        let platform = StreamPlatform(rawValue: d.string(forKey: "broadcast.platform") ?? "") ?? .youtube
        let server = d.string(forKey: "broadcast.serverURL") ?? platform.defaultServerURL
        let key = d.string(forKey: "broadcast.streamKey") ?? ""
        guard !key.isEmpty || d.string(forKey: "broadcast.serverURL") != nil else { return [] }
        return [StreamDestination(platform: platform, serverURL: server, streamKey: key)]
    }

    private func saveDestinations() {
        if let data = try? JSONEncoder().encode(destinations) { defaults.set(data, forKey: "broadcast.destinations") }
        for destination in destinations { sessions.first { $0.id == destination.id }?.update(destination) }
    }

    // MARK: Pipeline

    var outputHeight: Int { selectedResolution.height }

    private var outputSize: CGSize {
        CGSize(width: selectedResolution.width, height: selectedResolution.height)
    }

    /// Runs the frame renderer and microphone only while at least one output is active.
    private func updatePipeline() {
        let routing = OutputRoutingManager.shared
        let wantsNDI = routing.isNDIOutputActive && NDIRuntime.shared.isAvailable
        if wantsNDI != isNDIOutputRunning {
            sinks.set(ndi: wantsNDI ? NDISender(name: routing.ndiChannelName, fps: targetFps) : nil)
            isNDIOutputRunning = wantsNDI
        }
        let active = isRecording || wantsStream || isNDIOutputRunning
        if active, compositor == nil {
            let compositor = ProgramCompositor(appState: AppState.shared, size: outputSize, fps: targetFps)
            let sinks = self.sinks
            compositor.onFrame = { sample in sinks.append(video: sample) }
            compositor.start()
            self.compositor = compositor
            // Program audio comes from the mixer (faders, mutes, delay all applied).
            AudioMixerEngine.shared.onProgramAudio = { sample in sinks.append(audio: sample) }
        } else if !active, let compositor {
            compositor.stop()
            self.compositor = nil
            AudioMixerEngine.shared.onProgramAudio = nil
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

    static func describe(_ error: Error) -> String {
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
        if let error = error as? SRTConnection.Error {
            switch error {
            case .failedToConnect(let reason): return "the SRT server refused the connection (\(reason))"
            case .unsupportedUri: return "the SRT address isn't valid"
            default: return "the SRT connection failed"
            }
        }
        return error.localizedDescription
    }
}

// MARK: - Output sinks

/// The active recorder/streamer, readable from the compositor and audio threads.
final class OutputSinks: @unchecked Sendable {
    private let lock = NSLock()
    private var recorder: ProgramRecorder?
    private var streamers: [any StreamTransport] = []
    private var ndi: NDISender?
    
    func set(ndi: NDISender?) { lock.lock(); self.ndi = ndi; lock.unlock() }
    func set(recorder: ProgramRecorder?) { lock.lock(); self.recorder = recorder; lock.unlock() }
    func add(streamer: any StreamTransport) { lock.lock(); streamers.append(streamer); lock.unlock() }
    func remove(streamer: any StreamTransport) { lock.lock(); streamers.removeAll { $0 === streamer }; lock.unlock() }
    
    func append(video sample: MediaSample) {
        lock.lock(); let r = recorder, s = streamers, n = ndi; lock.unlock()
        r?.append(video: sample)
        s.forEach { $0.append(video: sample) }
        n?.send(video: sample)
    }
    
    func append(audio sample: AudioSample) {
        lock.lock(); let r = recorder, s = streamers, n = ndi; lock.unlock()
        r?.append(audio: sample)
        s.forEach { $0.append(audio: sample) }
        n?.send(audio: sample)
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
        // Makes the file playable every 2 seconds, so a crash or power cut loses only the last
        // moment. Without this, a recording that isn't stopped normally can't be opened at all.
        writer.movieFragmentInterval = CMTime(value: 2, timescale: 1)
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
