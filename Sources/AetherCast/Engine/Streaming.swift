import Foundation
import AVFoundation
import VideoToolbox
import HaishinKit
import RTMPHaishinKit
import SRTHaishinKit

// MARK: - Destinations

/// One place the stream goes: YouTube, Facebook, a custom RTMP(S) server or an SRT address.
public struct StreamDestination: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var platform: StreamPlatform
    public var serverURL: String
    public var streamKey: String
    public var isEnabled: Bool

    public init(id: UUID = UUID(), name: String? = nil, platform: StreamPlatform, serverURL: String? = nil,
                streamKey: String = "", isEnabled: Bool = true) {
        self.id = id
        self.name = name ?? platform.shortName
        self.platform = platform
        self.serverURL = serverURL ?? platform.defaultServerURL
        self.streamKey = streamKey
        self.isEnabled = isEnabled
    }

    public var protocolKind: StreamProtocol {
        serverURL.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("srt://") ? .srt : .rtmp
    }

    /// SRT carries everything (including any stream ID) in the address, so the key is optional there.
    public var isComplete: Bool {
        let url = serverURL.trimmingCharacters(in: .whitespaces).lowercased()
        let knownScheme = url.hasPrefix("rtmp://") || url.hasPrefix("rtmps://") || url.hasPrefix("srt://")
        let hasKey = !streamKey.trimmingCharacters(in: .whitespaces).isEmpty
        return knownScheme && (protocolKind == .srt || hasKey)
    }

    /// What's missing, in words for the operator; nil when ready.
    public var problem: String? {
        let url = serverURL.trimmingCharacters(in: .whitespaces).lowercased()
        if url.isEmpty { return "Add the server address." }
        if !(url.hasPrefix("rtmp://") || url.hasPrefix("rtmps://") || url.hasPrefix("srt://")) {
            return "The server address should start with rtmp://, rtmps:// or srt://."
        }
        if protocolKind == .rtmp && streamKey.trimmingCharacters(in: .whitespaces).isEmpty { return "Add the stream key." }
        return nil
    }
}

public enum StreamProtocol: Sendable { case rtmp, srt }

extension StreamPlatform {
    /// For menus. (The raw value is saved in settings, so it stays as it was.)
    public var title: String { self == .customRTMP ? "Custom server (RTMP, RTMPS or SRT)" : rawValue }

    public var shortName: String {
        switch self {
        case .youtube: return "YouTube"
        case .facebook: return "Facebook"
        case .twitch: return "Twitch"
        case .customRTMP: return "Custom server"
        }
    }
}

// MARK: - Transport

/// Encodes and sends Program to one server. Implementations must be safe to call from
/// the compositor and audio threads.
protocol StreamTransport: AnyObject, Sendable {
    func start(url: String, key: String, size: CGSize, fps: Int, bitrateKbps: Int) async throws
    func append(video sample: MediaSample)
    func append(audio sample: AudioSample)
    /// Waits until the connection is lost, then returns a reason. Returns nil if `stop()` was called.
    func waitForDisconnect() async -> String?
    func stop() async
    /// Measure the connection and adjust the picture's quality while live.
    func follow(_ quality: StreamQuality)
}

extension StreamTransport {
    func follow(_ quality: StreamQuality) {}
}

struct StreamSettings: Sendable, Equatable {
    var size: CGSize
    var fps: Int
    var bitrateKbps: Int
    /// Lower the quality when the connection can't keep up.
    var automaticQuality = true
}

// MARK: - Session (one destination, with reconnecting)

/// Keeps one destination live: connects, notices drops and reconnects with growing waits
/// until it works again or the operator stops it.
@MainActor
public final class StreamSession: ObservableObject, Identifiable {
    public enum State: Equatable, Sendable {
        case idle
        case connecting
        case live
        /// Waiting to try again after the connection dropped.
        case reconnecting(attempt: Int, reason: String)
        /// Couldn't connect the first time (usually a wrong address or key). Not retried.
        case failed(String)
    }

    /// Waits between reconnect attempts, in seconds; the last repeats.
    nonisolated static let retryDelays: [Double] = [2, 4, 8, 15, 30]

    public let id: UUID
    public private(set) var destination: StreamDestination
    @Published public private(set) var state: State = .idle
    /// Times the connection has dropped since Start.
    @Published public private(set) var dropCount = 0
    /// Measured once a second while live.
    @Published public private(set) var health = StreamHealth.good
    /// The video bitrate now, and the one chosen in Settings.
    @Published public private(set) var currentKbps = 0
    public private(set) var chosenKbps = 0

    private let makeTransport: (StreamProtocol) -> any StreamTransport
    private let sleep: @Sendable (Double) async -> Void
    private let attach: (any StreamTransport) -> Void
    private let detach: (any StreamTransport) -> Void
    private var transport: (any StreamTransport)?
    private var task: Task<Void, Never>?

    init(destination: StreamDestination,
         makeTransport: @escaping (StreamProtocol) -> any StreamTransport,
         attach: @escaping (any StreamTransport) -> Void,
         detach: @escaping (any StreamTransport) -> Void,
         sleep: @escaping @Sendable (Double) async -> Void = { try? await Task.sleep(nanoseconds: UInt64($0 * 1_000_000_000)) }) {
        self.id = destination.id
        self.destination = destination
        self.makeTransport = makeTransport
        self.attach = attach
        self.detach = detach
        self.sleep = sleep
    }

    public var isActive: Bool {
        switch state {
        case .connecting, .live, .reconnecting: return true
        case .idle, .failed: return false
        }
    }

    func start(_ settings: StreamSettings) {
        guard task == nil else { return }
        dropCount = 0
        state = .connecting
        health = .good
        chosenKbps = settings.bitrateKbps
        currentKbps = settings.bitrateKbps
        let quality = StreamQuality(maxKbps: settings.bitrateKbps, automatic: settings.automaticQuality)
        quality.onReading = { [weak self] kbps, health in
            Task { @MainActor in self?.show(kbps, health) }
        }
        let destination = self.destination
        task = Task { [weak self] in
            var hasBeenLive = false
            var attempt = 0
            while !Task.isCancelled {
                guard let self else { return }
                let transport = self.makeTransport(destination.protocolKind)
                self.transport = transport
                transport.follow(quality)
                do {
                    try await transport.start(url: destination.serverURL.trimmingCharacters(in: .whitespaces),
                                              key: destination.streamKey.trimmingCharacters(in: .whitespaces),
                                              size: settings.size, fps: settings.fps, bitrateKbps: quality.kbps)
                    if Task.isCancelled { await transport.stop(); return }
                    hasBeenLive = true
                    attempt = 0
                    self.state = .live
                    self.attach(transport)
                    let reason = await transport.waitForDisconnect()
                    self.detach(transport)
                    await transport.stop()
                    if Task.isCancelled || reason == nil { return }
                    self.dropCount += 1
                    quality.dropped()
                    attempt = 1
                    self.state = .reconnecting(attempt: attempt, reason: reason ?? "The connection dropped.")
                } catch {
                    await transport.stop()
                    if Task.isCancelled { return }
                    if !hasBeenLive {
                        // The first try failing is usually the address or key, not the network.
                        self.state = .failed(BroadcastEngine.describe(error))
                        self.transport = nil
                        self.task = nil
                        return
                    }
                    attempt += 1
                    self.state = .reconnecting(attempt: attempt, reason: BroadcastEngine.describe(error))
                }
                let delay = Self.retryDelays[min(attempt - 1, Self.retryDelays.count - 1)]
                await self.sleep(delay)
                if Task.isCancelled { return }
            }
        }
    }

    private func show(_ kbps: Int, _ health: StreamHealth) {
        guard state == .live else { return }
        if currentKbps != kbps { currentKbps = kbps }
        if self.health != health { self.health = health }
    }

    func stop() {
        task?.cancel()
        task = nil
        if let transport {
            detach(transport)
            Task { await transport.stop() }
        }
        transport = nil
        state = .idle
    }

    /// The destination's settings changed while stopped.
    func update(_ destination: StreamDestination) {
        guard !isActive else { return }
        self.destination = destination
        if case .failed = state { state = .idle }
    }

    public var statusText: String {
        switch state {
        case .idle: return "Off"
        case .connecting: return "Connecting…"
        case .live:
            let live = dropCount == 0 ? "Live" : "Live (reconnected \(dropCount)×)"
            let lowered = currentKbps < chosenKbps ? " Quality lowered to \(currentKbps.formatted()) kbps." : ""
            return "\(live). Connection: \(health.title).\(lowered)"
        case .reconnecting(let attempt, let reason): return "Reconnecting, try \(attempt). \(reason)"
        case .failed(let message): return "Couldn't connect: \(message)"
        }
    }
}

// MARK: - RTMP

final class RTMPTransport: StreamTransport, @unchecked Sendable {
    static let tooSlow = "The internet connection is too slow to keep up."
    private let connection = RTMPConnection()
    private let stream: RTMPStream
    private let stopped = AsyncFlag()
    private var quality: StreamQuality?
    func follow(_ quality: StreamQuality) { self.quality = quality }

    init() { stream = RTMPStream(connection: connection) }

    func start(url: String, key: String, size: CGSize, fps: Int, bitrateKbps: Int) async throws {
        try await stream.setVideoSettings(VideoCodecSettings(
            videoSize: size,
            bitRate: bitrateKbps * 1000,
            profileLevel: kVTProfileLevel_H264_High_AutoLevel as String,
            maxKeyFrameIntervalDuration: 2,
            // Room for the highest quality, whatever this connection starts at.
            dataRateLimits: [Double(max(bitrateKbps, quality?.maxKbps ?? 0)) * 1000 / 8 * 1.5, 1],
            expectedFrameRate: Double(fps)
        ))
        try await stream.setAudioSettings(AudioCodecSettings(bitRate: 128_000))
        _ = try await connection.connect(url)
        _ = try await stream.publish(key)
        if let quality { await stream.setBitRateStrategy(QualityStrategy(quality: quality, mamimumVideoBitRate: quality.maxKbps * 1000)) }
    }

    func append(video sample: MediaSample) { Task { await stream.append(sample.buffer) } }
    func append(audio sample: AudioSample) { Task { await stream.append(sample.buffer, when: sample.time) } }

    func waitForDisconnect() async -> String? {
        // The status stream reports a close; polling also catches a connection that died quietly.
        // The group only returns once every task in it has ended, so each must end when cancelled.
        await withTaskGroup(of: String?.self) { group in
            group.addTask { [connection] in
                for await status in await connection.status {
                    switch status.code {
                    case RTMPConnection.Code.connectClosed.rawValue: return "The server closed the connection."
                    case RTMPConnection.Code.connectFailed.rawValue: return "The connection failed."
                    case RTMPConnection.Code.connectIdleTimeOut.rawValue: return "The connection timed out."
                    case RTMPConnection.Code.connectNetworkChange.rawValue: return "The network changed."
                    default: continue
                    }
                }
                return "The connection dropped."
            }
            group.addTask { [connection, stopped, quality] in
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                    if await stopped.isSet { return nil }
                    if await !connection.connected { return "The connection dropped." }
                    if quality?.isTooFarBehind == true { return Self.tooSlow }
                }
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return await stopped.isSet ? nil : first
        }
    }

    func stop() async {
        await stopped.set()
        _ = try? await stream.close()
        try? await connection.close()
    }
}

// MARK: - SRT

final class SRTTransport: StreamTransport, @unchecked Sendable {
    private let connection = SRTConnection()
    private let stream: SRTStream
    private let stopped = AsyncFlag()
    private var quality: StreamQuality?
    func follow(_ quality: StreamQuality) { self.quality = quality }

    init() { stream = SRTStream(connection: connection) }

    func start(url: String, key: String, size: CGSize, fps: Int, bitrateKbps: Int) async throws {
        try await stream.setVideoSettings(VideoCodecSettings(
            videoSize: size,
            bitRate: bitrateKbps * 1000,
            profileLevel: kVTProfileLevel_H264_High_AutoLevel as String,
            maxKeyFrameIntervalDuration: 2,
            // Room for the highest quality, whatever this connection starts at.
            dataRateLimits: [Double(max(bitrateKbps, quality?.maxKbps ?? 0)) * 1000 / 8 * 1.5, 1],
            expectedFrameRate: Double(fps)
        ))
        try await stream.setAudioSettings(AudioCodecSettings(bitRate: 128_000))
        try await connection.connect(URL(string: url))
        guard await connection.connected else { throw StreamError.notConnected }
        await stream.publish()
        if let quality { await stream.setBitRateStrategy(QualityStrategy(quality: quality, mamimumVideoBitRate: quality.maxKbps * 1000)) }
    }

    func append(video sample: MediaSample) { Task { await stream.append(sample.buffer) } }
    func append(audio sample: AudioSample) { Task { await stream.append(sample.buffer, when: sample.time) } }

    /// SRT doesn't always report a dead link, so this also watches that packets keep going out.
    func waitForDisconnect() async -> String? {
        var lastSent: Int64 = -1
        var stalledSince: Date?
        while await !stopped.isSet {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if await stopped.isSet { return nil }
            guard await connection.connected, let data = await connection.performanceData else {
                return "The connection dropped."
            }
            if quality?.isTooFarBehind == true { return RTMPTransport.tooSlow }
            if data.pktSentTotal > lastSent {
                lastSent = data.pktSentTotal
                stalledSince = nil
            } else if let since = stalledSince {
                if Date().timeIntervalSince(since) > 10 { return "Nothing has reached the server for 10 seconds." }
            } else {
                stalledSince = Date()
            }
        }
        return nil
    }

    func stop() async {
        await stopped.set()
        await stream.close()
        await connection.close()
    }
}

enum StreamError: LocalizedError {
    case notConnected
    var errorDescription: String? { "the SRT server didn't accept the connection" }
}

/// A one-way switch that tasks can wait on.
actor AsyncFlag {
    private(set) var isSet = false
    func set() { isSet = true }
}
