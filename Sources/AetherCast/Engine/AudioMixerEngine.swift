import Foundation
import SwiftUI
import Combine
import AVFoundation
import CoreAudio
import AudioToolbox
import MediaToolbox

public struct AudioInputDevice: Identifiable, Hashable, Sendable {
    public let id: String      // CoreAudio device UID
    public let name: String
}

/// The program audio mix. Sources: one audio interface/microphone and the soundtrack of every
/// video-file input. Faders, pan, mute, solo and audio-follow-video act on the real signal; the
/// mixed result feeds recording/streaming and, optionally, this Mac's speakers or headphones.
@MainActor
public final class AudioMixerEngine: ObservableObject {
    public static let shared = AudioMixerEngine()
    
    @Published public var channels: [AudioChannel] = [] { didSet { if !suppressApply { applyChannelSettings() } } }
    @Published public var masterVolume: Double = 0.90 { didSet { core.setMaster(volume: masterVolume, muted: isMasterMuted) } }
    @Published public var isMasterMuted = false { didSet { core.setMaster(volume: masterVolume, muted: isMasterMuted) } }
    @Published public private(set) var masterPeakLeft: Float = 0
    @Published public private(set) var masterPeakRight: Float = 0
    @Published public private(set) var isLimiterEngaged = false
    
    @Published public private(set) var inputDevices: [AudioInputDevice] = []
    /// Persisted app preferences.
    @Published public var inputDeviceUID: String? {
        didSet { UserDefaults.standard.set(inputDeviceUID, forKey: "audio.inputDevice"); rebuildDeviceChannel() }
    }
    @Published public var delayMs: Double {
        didSet { UserDefaults.standard.set(delayMs, forKey: "audio.delayMs"); core.setDelay(ms: delayMs) }
    }
    @Published public var isMonitoring: Bool {
        didSet { UserDefaults.standard.set(isMonitoring, forKey: "audio.monitor"); core.setMonitoring(isMonitoring) }
    }
    @Published public private(set) var microphoneAccess = AVCaptureDevice.authorizationStatus(for: .audio)
    
    /// Receives the finished program mix (for recording/streaming). Called on an audio thread.
    var onProgramAudio: (@Sendable (AudioSample) -> Void)? {
        get { core.onProgramAudio }
        set { core.onProgramAudio = newValue }
    }
    
    private let core = AudioCore()
    private var meterTimer: Timer?
    private var programInputID: UUID?
    
    public init() {
        let d = UserDefaults.standard
        inputDeviceUID = d.string(forKey: "audio.inputDevice")
        delayMs = d.double(forKey: "audio.delayMs")
        isMonitoring = d.bool(forKey: "audio.monitor")
        core.setDelay(ms: delayMs)
        core.setMonitoring(isMonitoring)
        core.setMaster(volume: masterVolume, muted: isMasterMuted)
        refreshDevices()
        startMetering()
    }
    
    // MARK: Devices
    
    public func refreshDevices() {
        let session = AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone, .external], mediaType: .audio, position: .unspecified)
        inputDevices = session.devices.map { AudioInputDevice(id: $0.uniqueID, name: $0.localizedName) }
        microphoneAccess = AVCaptureDevice.authorizationStatus(for: .audio)
        rebuildDeviceChannel()
    }
    
    public func requestMicrophoneAccess() {
        AVCaptureDevice.requestAccess(for: .audio) { _ in
            Task { @MainActor in AudioMixerEngine.shared.refreshDevices() }
        }
    }
    
    private var activeDevice: AudioInputDevice? {
        inputDevices.first { $0.id == inputDeviceUID }
            ?? AVCaptureDevice.default(for: .audio).flatMap { d in inputDevices.first { $0.id == d.uniqueID } }
            ?? inputDevices.first
    }
    
    /// Keeps exactly one channel for the chosen audio interface, at the front of the mixer.
    private func rebuildDeviceChannel() {
        let existing = channels.first { if case .device = $0.source { return true } else { return false } }
        var rest = channels.filter { if case .device = $0.source { return false } else { return true } }
        if let device = activeDevice {
            var channel = existing ?? AudioChannel(source: .device(device.id), name: device.name, sourceName: "Audio input", volume: 0.85)
            channel.source = .device(device.id)
            channel.name = device.name
            rest.insert(channel, at: 0)
            if microphoneAccess == .authorized {
                core.setInputDevice(uid: device.id)
            } else if microphoneAccess == .notDetermined {
                requestMicrophoneAccess()
            }
        } else {
            core.setInputDevice(uid: nil)
        }
        channels = rest
    }
    
    // MARK: Video soundtracks
    
    /// Adds or removes channels so each video-file input has one (called when inputs change).
    public func syncVideoChannels(inputs: [VideoInput]) {
        let videos = inputs.filter { $0.type == .videoFile }
        let ids = Set(videos.map(\.id))
        var updated = channels.filter {
            if $0.source == Self.slideVideoChannel { return true }
            if case .videoInput(let id) = $0.source { return ids.contains(id) } else { return true }
        }
        for video in videos where !updated.contains(where: { $0.source == .videoInput(video.id) }) {
            // Video sound follows the picture by default: heard only while the video is on Program.
            updated.append(AudioChannel(source: .videoInput(video.id), name: video.name, sourceName: "Video",
                                        volume: 0.85, audioFollowVideo: true))
        }
        for i in updated.indices {
            if case .videoInput(let id) = updated[i].source, let video = videos.first(where: { $0.id == id }) {
                updated[i].name = video.name
            }
        }
        core.removeVideoSources(except: ids.union(core.slideVideoKeys))
        channels = updated
    }
    
    /// Routes a video player's soundtrack into the mixer instead of straight to the speakers.
    public func attachVideoAudio(inputID: UUID, item: AVPlayerItem) {
        let core = self.core
        Task {
            guard let track = try? await item.asset.loadTracks(withMediaType: .audio).first else { return }
            core.attachTap(inputID: inputID, item: item, track: track)
        }
    }
    
    /// Channel shared by every video played from a slide (announcement videos).
    public static let slideVideoChannel = AudioChannelSource.videoInput(UUID(uuidString: "5A1DE000-0000-4000-8000-00000000F00D")!)
    
    /// Routes a slide video's soundtrack to the shared "Slide videos" channel.
    public func attachSlideVideoAudio(item: AVPlayerItem) {
        if !channels.contains(where: { $0.source == Self.slideVideoChannel }) {
            channels.append(AudioChannel(source: Self.slideVideoChannel, name: "Slide videos", sourceName: "Presentation", volume: 0.85))
        }
        let core = self.core
        let key = UUID()
        Task {
            guard let track = try? await item.asset.loadTracks(withMediaType: .audio).first else { return }
            core.attachTap(inputID: key, item: item, track: track, channel: Self.slideVideoChannel)
        }
    }
    
    // MARK: Switching
    
    /// Mutes every channel; when every channel is already muted, unmutes them all instead.
    /// The panic button also restores — one control, one predictable behavior everywhere.
    public func toggleMuteAll() {
        let mute = !channels.allSatisfy(\.isMuted)
        var updated = channels
        for i in updated.indices { updated[i].isMuted = mute }
        channels = updated
    }

    /// Tells the mixer which input is live, so follow-video channels open and close with it.
    public func handleAudioFollowVideo(programInputID: UUID?) {
        self.programInputID = programInputID
        applyChannelSettings()
    }

    /// Whether a channel is in the mix that goes out. The operator's mute always wins;
    /// following the picture is separate, so switching inputs never undoes a mute.
    /// There is deliberately no Solo: this mix is the stream and recording, so soloing
    /// here would silence everyone else for the audience.
    public func isAudible(_ channel: AudioChannel) -> Bool {
        if channel.isMuted { return false }
        if channel.audioFollowVideo, case .videoInput(let id) = channel.source { return id == programInputID }
        return true
    }

    private func applyChannelSettings() {
        for channel in channels {
            core.setChannel(channel.source, volume: isAudible(channel) ? Float(channel.volume) : 0, pan: Float(channel.pan))
        }
    }

    // MARK: Meters
    
    private func startMetering() {
        let timer = Timer(timeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateMeters() }
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }
    
    private func updateMeters() {
        let levels = core.takePeaks()
        var updated = channels
        var changed = false
        for i in updated.indices {
            let peak = levels.channels[updated[i].source] ?? (0, 0)
            if updated[i].peakLevelLeft != peak.0 || updated[i].peakLevelRight != peak.1 {
                updated[i].peakLevelLeft = peak.0
                updated[i].peakLevelRight = peak.1
                updated[i].isClipping = max(peak.0, peak.1) >= 0.99
                changed = true
            }
        }
        // Meter updates don't need to re-apply mixer settings.
        if changed { withoutApplying { channels = updated } }
        masterPeakLeft = levels.master.0
        masterPeakRight = levels.master.1
        isLimiterEngaged = max(levels.master.0, levels.master.1) >= 0.99
    }
    
    private var suppressApply = false
    private func withoutApplying(_ body: () -> Void) {
        suppressApply = true; body(); suppressApply = false
    }
}

// MARK: - Audio graph

/// AVAudioEngine graph, used from the main thread (setup) and audio threads (taps, meters).
///
///   device input ─► channel mixer ─┐
///   video tap ──► source node ─► channel mixer ─┼─► program mixer ─► delay ─► monitor mixer ─► speakers
///                                                         (program tap → recording/stream)
final class AudioCore: @unchecked Sendable {
    var onProgramAudio: (@Sendable (AudioSample) -> Void)?
    
    private let engine = AVAudioEngine()
    private let programMixer = AVAudioMixerNode()
    private let delay = AVAudioUnitDelay()
    private let lock = NSLock()
    private var channelMixers: [AudioChannelSource: AVAudioMixerNode] = [:]
    private var pendingSettings: [AudioChannelSource: (Float, Float)] = [:]
    private var deviceUID: String?
    private var videoRings: [UUID: AudioRing] = [:]
    private var videoNodes: [UUID: AVAudioSourceNode] = [:]
    private var peaks: [AudioChannelSource: (Float, Float)] = [:]
    private var masterPeak: (Float, Float) = (0, 0)
    private let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2)!
    
    init() {
        engine.attach(programMixer)
        engine.attach(delay)
        delay.feedback = 0
        delay.wetDryMix = 100
        delay.lowPassCutoff = 20_000
        engine.connect(programMixer, to: delay, format: format)
        engine.connect(delay, to: engine.mainMixerNode, format: format)
        
        delay.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, time in
            guard let self else { return }
            let peak = Self.peak(buffer)
            self.lock.lock(); self.masterPeak = (max(self.masterPeak.0, peak.0), max(self.masterPeak.1, peak.1)); self.lock.unlock()
            self.onProgramAudio?(AudioSample(buffer: buffer, time: time))
        }
        startEngine()
    }
    
    private func startEngine() {
        guard !engine.isRunning else { return }
        engine.prepare()
        try? engine.start()
    }
    
    // MARK: Settings
    
    func setMaster(volume: Double, muted: Bool) {
        programMixer.outputVolume = muted ? 0 : Float(volume)
    }
    
    func setDelay(ms: Double) {
        delay.delayTime = max(0, min(2, ms / 1000))
        delay.bypass = ms <= 0
    }
    
    /// Speakers/headphones get the program mix only when monitoring (avoids feedback with a live mic).
    func setMonitoring(_ on: Bool) {
        engine.mainMixerNode.outputVolume = on ? 1 : 0
    }
    
    func setChannel(_ source: AudioChannelSource, volume: Float, pan: Float) {
        lock.lock()
        pendingSettings[source] = (volume, pan)
        let mixer = channelMixers[source]
        lock.unlock()
        mixer?.outputVolume = volume
        mixer?.pan = pan
    }
    
    private func makeChannelMixer(_ source: AudioChannelSource) -> AVAudioMixerNode {
        let mixer = AVAudioMixerNode()
        engine.attach(mixer)
        engine.connect(mixer, to: programMixer, format: format)
        mixer.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            let peak = Self.peak(buffer)
            self.lock.lock()
            let old = self.peaks[source] ?? (0, 0)
            self.peaks[source] = (max(old.0, peak.0), max(old.1, peak.1))
            self.lock.unlock()
        }
        lock.lock()
        channelMixers[source] = mixer
        let settings = pendingSettings[source]
        lock.unlock()
        if let settings { mixer.outputVolume = settings.0; mixer.pan = settings.1 }
        return mixer
    }
    
    // MARK: Device input
    
    func setInputDevice(uid: String?) {
        guard uid != deviceUID else { return }
        if let old = deviceUID {
            let source = AudioChannelSource.device(old)
            lock.lock(); let mixer = channelMixers.removeValue(forKey: source); lock.unlock()
            if let mixer { engine.disconnectNodeOutput(engine.inputNode); engine.detach(mixer) }
        }
        deviceUID = uid
        guard let uid, let deviceID = Self.deviceID(forUID: uid), let unit = engine.inputNode.audioUnit else { return }
        
        engine.stop()
        var id = deviceID
        AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &id, UInt32(MemoryLayout<AudioDeviceID>.size))
        let inputFormat = engine.inputNode.outputFormat(forBus: 0)
        if inputFormat.sampleRate > 0, inputFormat.channelCount > 0 {
            let mixer = makeChannelMixer(.device(uid))
            engine.connect(engine.inputNode, to: mixer, format: inputFormat)
        }
        startEngine()
    }
    
    private static func deviceID(forUID uid: String) -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var cfUID = uid as CFString
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyTranslateUIDToDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = withUnsafeMutablePointer(to: &cfUID) { uidPtr in
            AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address,
                                       UInt32(MemoryLayout<CFString>.size), uidPtr, &size, &deviceID)
        }
        return status == noErr && deviceID != 0 ? deviceID : nil
    }
    
    // MARK: Video soundtracks
    
    /// Installs a processing tap on a video's audio track. The tap moves the decoded audio into a
    /// ring buffer (silencing the player's own output); a source node plays it into the mixer.
    /// `channel` is the mixer channel the sound goes to (defaults to the input's own channel).
    func attachTap(inputID: UUID, item: AVPlayerItem, track: AVAssetTrack, channel: AudioChannelSource? = nil) {
        let channel = channel ?? .videoInput(inputID)
        let ring = AudioRing(capacityFrames: 48_000)
        let context = Unmanaged.passRetained(ring).toOpaque()
        var callbacks = MTAudioProcessingTapCallbacks(
            version: kMTAudioProcessingTapCallbacksVersion_0,
            clientInfo: context,
            init: { _, clientInfo, storageOut in storageOut.pointee = clientInfo },
            finalize: { tap in Unmanaged<AudioRing>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).release() },
            prepare: { tap, _, format in
                Unmanaged<AudioRing>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue().prepare(format.pointee)
            },
            unprepare: nil,
            process: { tap, frames, _, bufferList, framesOut, flagsOut in
                guard MTAudioProcessingTapGetSourceAudio(tap, frames, bufferList, flagsOut, nil, framesOut) == noErr else { return }
                let ring = Unmanaged<AudioRing>.fromOpaque(MTAudioProcessingTapGetStorage(tap)).takeUnretainedValue()
                ring.write(UnsafeMutableAudioBufferListPointer(bufferList), frames: Int(framesOut.pointee))
                // Silence the player's direct output; the mixer plays this audio instead.
                for buffer in UnsafeMutableAudioBufferListPointer(bufferList) {
                    if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
                }
            }
        )
        var tap: MTAudioProcessingTap?
        guard MTAudioProcessingTapCreate(kCFAllocatorDefault, &callbacks, kMTAudioProcessingTapCreationFlag_PostEffects, &tap) == noErr,
              let tap else {
            Unmanaged<AudioRing>.fromOpaque(context).release()
            return
        }
        let params = AVMutableAudioMixInputParameters(track: track)
        params.audioTapProcessor = tap
        let mix = AVMutableAudioMix()
        mix.inputParameters = [params]
        
        // The player node is built once the tap reports the file's real sample rate.
        ring.onPrepare = { [weak self] in
            DispatchQueue.main.async { self?.installVideoNode(inputID: inputID, ring: ring, channel: channel) }
        }
        DispatchQueue.main.async { item.audioMix = mix }
    }
    
    /// Plays a video's ring buffer into its channel mixer (which converts to 48 kHz).
    private func installVideoNode(inputID: UUID, ring: AudioRing, channel: AudioChannelSource) {
        do {
            let sourceFormat = AVAudioFormat(standardFormatWithSampleRate: ring.sampleRate, channels: 2)!
            let node = AVAudioSourceNode(format: sourceFormat) { _, _, frameCount, audioBufferList in
                ring.read(UnsafeMutableAudioBufferListPointer(audioBufferList), frames: Int(frameCount))
                return noErr
            }
            lock.lock()
            let old = videoNodes[inputID]
            videoRings[inputID] = ring
            videoNodes[inputID] = node
            lock.unlock()
            if let old { engine.detach(old) }
            engine.attach(node)
            lock.lock(); let existing = channelMixers[channel]; lock.unlock()
            let mixer = existing ?? makeChannelMixer(channel)
            // Several videos can share a channel (slide videos), so use a free input bus.
            engine.connect(node, to: mixer, fromBus: 0, toBus: mixer.nextAvailableInputBus, format: sourceFormat)
            startEngine()
        }
    }
    
    /// Node keys of slide videos (kept when input channels are cleaned up).
    var slideVideoKeys: Set<UUID> {
        lock.lock(); defer { lock.unlock() }
        return Set(videoNodes.keys.filter { key in channelMixers[.videoInput(key)] == nil })
    }
    
    func removeVideoSources(except keep: Set<UUID>) {
        lock.lock()
        let removed = videoNodes.filter { !keep.contains($0.key) }
        for id in removed.keys {
            videoNodes[id] = nil; videoRings[id] = nil
        }
        let mixers = removed.keys.compactMap { channelMixers.removeValue(forKey: .videoInput($0)) }
        lock.unlock()
        for node in removed.values { engine.detach(node) }
        for mixer in mixers { engine.detach(mixer) }
    }
    
    // MARK: Meters
    
    /// Peak levels since the last call (0...1), then resets them.
    func takePeaks() -> (channels: [AudioChannelSource: (Float, Float)], master: (Float, Float)) {
        lock.lock(); defer { lock.unlock() }
        let result = (peaks, masterPeak)
        peaks.removeAll()
        masterPeak = (0, 0)
        return result
    }
    
    private static func peak(_ buffer: AVAudioPCMBuffer) -> (Float, Float) {
        guard let data = buffer.floatChannelData else { return (0, 0) }
        let frames = Int(buffer.frameLength)
        func channelPeak(_ c: Int) -> Float {
            var m: Float = 0
            let p = data[min(c, Int(buffer.format.channelCount) - 1)]
            for i in 0..<frames { m = max(m, abs(p[i])) }
            return min(1, m)
        }
        return (channelPeak(0), channelPeak(1))
    }
}

/// Single-producer/single-consumer audio buffer between a player tap and the mixer.
/// Stores stereo float samples; mono sources are duplicated to both sides.
final class AudioRing: @unchecked Sendable {
    private let lock = NSLock()
    private var left: [Float], right: [Float]
    private var readIndex = 0, writeIndex = 0, count = 0
    private(set) var sampleRate: Double = 48_000
    private var isInterleaved = false
    private var sourceChannels = 2
    var onPrepare: (() -> Void)?
    
    init(capacityFrames: Int) {
        left = [Float](repeating: 0, count: capacityFrames)
        right = [Float](repeating: 0, count: capacityFrames)
    }
    
    func prepare(_ format: AudioStreamBasicDescription) {
        lock.lock()
        sampleRate = format.mSampleRate > 0 ? format.mSampleRate : 48_000
        isInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved == 0
        sourceChannels = max(1, Int(format.mChannelsPerFrame))
        readIndex = 0; writeIndex = 0; count = 0
        lock.unlock()
        onPrepare?()
    }
    
    func write(_ buffers: UnsafeMutableAudioBufferListPointer, frames: Int) {
        guard frames > 0, let first = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return }
        lock.lock(); defer { lock.unlock() }
        let second = buffers.count > 1 ? buffers[1].mData?.assumingMemoryBound(to: Float.self) : nil
        let capacity = left.count
        for i in 0..<frames {
            let l: Float, r: Float
            if isInterleaved && sourceChannels > 1 {
                l = first[i * sourceChannels]; r = first[i * sourceChannels + 1]
            } else {
                l = first[i]; r = second?[i] ?? first[i]
            }
            left[writeIndex] = l; right[writeIndex] = r
            writeIndex = (writeIndex + 1) % capacity
            if count == capacity { readIndex = (readIndex + 1) % capacity } else { count += 1 }
        }
    }
    
    func read(_ buffers: UnsafeMutableAudioBufferListPointer, frames: Int) {
        lock.lock(); defer { lock.unlock() }
        let capacity = left.count
        let outs = buffers.compactMap { $0.mData?.assumingMemoryBound(to: Float.self) }
        for i in 0..<frames {
            var l: Float = 0, r: Float = 0
            if count > 0 {
                l = left[readIndex]; r = right[readIndex]
                readIndex = (readIndex + 1) % capacity
                count -= 1
            }
            if outs.count > 0 { outs[0][i] = l }
            if outs.count > 1 { outs[1][i] = r }
        }
    }
}
