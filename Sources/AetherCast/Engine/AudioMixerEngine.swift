import Foundation
import SwiftUI
import Combine
import AVFoundation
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
        didSet {
            let d = UserDefaults.standard
            d.set(inputDeviceUID, forKey: "audio.inputDevice")
            d.set(inputDevices.first { $0.id == inputDeviceUID }?.name, forKey: "audio.inputDeviceName")
            rebuildDeviceChannel(operatorChose: true)
        }
    }
    @Published public var delayMs: Double {
        didSet { UserDefaults.standard.set(delayMs, forKey: "audio.delayMs"); core.setDelay(ms: delayMs) }
    }
    @Published public var isMonitoring: Bool {
        didSet { UserDefaults.standard.set(isMonitoring, forKey: "audio.monitor"); core.setMonitoring(isMonitoring) }
    }
    /// Why sound may be missing from the stream and recording, in plain words. nil = all good.
    @Published public private(set) var problem: String?
    /// The chosen device isn't connected, so another one (or none) is being used.
    private var deviceProblem: String?
    private var deviceObservers: [NSObjectProtocol] = []
    private var ticks = 0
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
        for name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification] {
            deviceObservers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard (note.object as? AVCaptureDevice)?.hasMediaType(.audio) == true else { return }
                MainActor.assumeIsolated { self?.refreshDevices() }
            })
        }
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
    
    private var defaultDevice: AudioInputDevice? {
        AVCaptureDevice.default(for: .audio).flatMap { d in inputDevices.first { $0.id == d.uniqueID } } ?? inputDevices.first
    }

    /// Which device to use. While the mix is going out, the app never moves to another
    /// microphone by itself: that could put the operator's conversation on the stream.
    nonisolated static func chooseDevice(chosen: String?, current: String?, fallback: String?, connected: Set<String>,
                                         isOnAir: Bool, operatorChose: Bool) -> String? {
        if let chosen, connected.contains(chosen) { return chosen }
        if isOnAir, !operatorChose, let current { return connected.contains(current) ? current : nil }
        return fallback
    }

    /// Keeps exactly one channel for the audio interface, at the front of the mixer.
    private func rebuildDeviceChannel(operatorChose: Bool = false) {
        let existing = channels.first { if case .device = $0.source { return true } else { return false } }
        var rest = channels.filter { if case .device = $0.source { return false } else { return true } }
        var current: String?
        if case .device(let id)? = existing?.source { current = id }

        let uid = Self.chooseDevice(chosen: inputDeviceUID, current: current, fallback: defaultDevice?.id,
                                    connected: Set(inputDevices.map(\.id)),
                                    isOnAir: onProgramAudio != nil, operatorChose: operatorChose)
        let missing = inputDeviceUID.flatMap { id in inputDevices.contains { $0.id == id } ? nil : id } != nil
        let missingName = UserDefaults.standard.string(forKey: "audio.inputDeviceName") ?? "Your chosen audio device"

        guard let device = inputDevices.first(where: { $0.id == uid }) else {
            // Keep a lost device's strip, with its fader and mute, for when it is plugged back in.
            core.setInputDevice(uid: nil)
            deviceProblem = existing.map { "\($0.name) was unplugged. Plug it back in, or choose another device in Settings → Audio." }
                ?? "No microphone or audio interface is connected."
            if existing == nil { channels = rest }
            updateProblem()
            return
        }
        deviceProblem = missing ? "\(missingName) isn't connected. Using \(device.name) instead." : nil

        var channel = existing ?? AudioChannel(source: .device(device.id), name: device.name, sourceName: "Audio input", volume: 0.85)
        channel.source = .device(device.id)
        channel.name = device.name
        rest.insert(channel, at: 0)
        if AppStorageLocation.isRunningTests {
            // Tests never open the microphone.
        } else if microphoneAccess == .authorized {
            core.setInputDevice(uid: device.id)
        } else if microphoneAccess == .notDetermined {
            requestMicrophoneAccess()
        }
        channels = rest
        updateProblem()
    }

    private func updateProblem() {
        let new: String?
        if let error = core.engineError {
            new = "Sound isn't running: \(error). Trying again…"
        } else if microphoneAccess == .denied || microphoneAccess == .restricted {
            new = "AetherCast isn't allowed to use the microphone. Turn it on in Settings → Audio."
        } else if let deviceProblem {
            new = deviceProblem
        } else if core.isDeviceSilent {
            new = "Nothing is arriving from the audio device. Trying again…"
        } else {
            new = nil
        }
        if new != problem { problem = new }
    }

    // MARK: Video soundtracks
    
    /// Adds or removes channels so each video-file input has one (called when inputs change).
    public func syncVideoChannels(inputs: [VideoInput]) {
        let videos = inputs.filter { $0.type == .videoFile || $0.type == .ndi }
        let ids = Set(videos.map(\.id))
        var updated = channels.filter {
            if $0.source == Self.slideVideoChannel { return true }
            if case .videoInput(let id) = $0.source { return ids.contains(id) } else { return true }
        }
        for video in videos where !updated.contains(where: { $0.source == .videoInput(video.id) }) {
            // Video sound follows the picture by default: heard only while the video is on Program.
            // NDI starts muted: a camera's own microphone would otherwise join the sound desk's
            // mix every time that camera goes live.
            updated.append(AudioChannel(source: .videoInput(video.id), name: video.name,
                                        sourceName: video.type == .ndi ? "NDI" : "Video",
                                        volume: 0.85, isMuted: video.type == .ndi, audioFollowVideo: true))
        }
        for i in updated.indices {
            if case .videoInput(let id) = updated[i].source, let video = videos.first(where: { $0.id == id }) {
                updated[i].name = video.name
            }
        }
        core.removeVideoSources(except: ids.union(core.slideVideoKeys))
        core.removeLiveSources(except: Set(inputs.filter { $0.type == .ndi }.map { .videoInput($0.id) }))
        channels = updated
    }

    /// Where an NDI input's sound goes. Creates its place in the mix the first time.
    func liveBuffer(inputID: UUID) -> LiveAudioBuffer { core.attachLive(.videoInput(inputID)) }
    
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
    @discardableResult
    public func attachSlideVideoAudio(item: AVPlayerItem) -> UUID {
        if !channels.contains(where: { $0.source == Self.slideVideoChannel }) {
            channels.append(AudioChannel(source: Self.slideVideoChannel, name: "Slide videos", sourceName: "Presentation", volume: 0.85))
        }
        let core = self.core
        let key = UUID()
        Task {
            guard let track = try? await item.asset.loadTracks(withMediaType: .audio).first else { return }
            core.attachTap(inputID: key, item: item, track: track, channel: Self.slideVideoChannel)
        }
        return key
    }

    /// Disconnects a slide video that's no longer in the service.
    public func detachSlideVideoAudio(key: UUID) {
        core.removeVideoSource(key)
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
            core.setProcessing(channel.source, processing(for: channel.source))
        }
    }

    // MARK: Tone and level

    /// Saved per source (microphone or video), so it comes back next time.
    @Published public private(set) var processingSettings: [String: ChannelProcessing] = {
        guard let data = UserDefaults.standard.data(forKey: "audio.processing"),
              let saved = try? JSONDecoder().decode([String: ChannelProcessing].self, from: data) else { return [:] }
        return saved
    }()

    static func key(_ source: AudioChannelSource) -> String {
        switch source {
        case .device(let uid): return "device:\(uid)"
        case .videoInput(let id): return "video:\(id.uuidString)"
        }
    }

    public func processing(for source: AudioChannelSource) -> ChannelProcessing {
        processingSettings[Self.key(source)] ?? .off
    }

    public func setProcessing(_ settings: ChannelProcessing, for source: AudioChannelSource) {
        processingSettings[Self.key(source)] = settings
        if let data = try? JSONEncoder().encode(processingSettings) { UserDefaults.standard.set(data, forKey: "audio.processing") }
        core.setProcessing(source, settings)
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
        ticks += 1
        if ticks % 20 == 0 { // once a second
            core.checkHealth()
            updateProblem()
        }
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
/// The engine only ever uses the Mac's output. Never touch `engine.inputNode`: on macOS it
/// shares one unit with the output, so selecting a microphone there stops the whole mix.
///
///   device / NDI ─► live buffer ─► source node ─► channel mixer ─┐
///   video tap ──► source node ─► channel mixer ─┼─► program mixer ─► delay ─► monitor mixer ─► speakers
///                                                         (program tap → recording/stream)
final class AudioCore: @unchecked Sendable {
    var onProgramAudio: (@Sendable (AudioSample) -> Void)?
    
    private let engine = AVAudioEngine()
    private let programMixer = AVAudioMixerNode()
    private let delay = AVAudioUnitDelay()
    private let silence = AVAudioSourceNode { isSilence, _, _, list in
        for buffer in UnsafeMutableAudioBufferListPointer(list) {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        isSilence.pointee = true
        return noErr
    }
    private let lock = NSLock()
    private var channelMixers: [AudioChannelSource: AVAudioMixerNode] = [:]
    private var pendingSettings: [AudioChannelSource: (Float, Float)] = [:]
    private var deviceUID: String?
    private var deviceCapture: AudioDeviceCapture?
    private var liveBuffers: [AudioChannelSource: LiveAudioBuffer] = [:]
    private var liveNodes: [AudioChannelSource: AVAudioSourceNode] = [:]
    private var configObserver: NSObjectProtocol?
    /// Why the engine couldn't start, if it couldn't. Main thread only.
    private(set) var engineError: String?
    private(set) var isDeviceSilent = false
    private var renderCount = 0, lastRenderCount = -1, stalledChecks = 0
    private var lastDeliveryCount = -1, quietChecks = 0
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
        delay.delayTime = 0 // the unit's own default is a whole second
        delay.bypass = true
        // A silent source that is always connected. Without one, macOS doesn't run the mix
        // at all, and never plays channels added to it later (with no error either).
        engine.attach(silence)
        engine.connect(silence, to: programMixer, format: format)
        engine.connect(programMixer, to: delay, format: format)
        engine.connect(delay, to: engine.mainMixerNode, format: format)
        
        delay.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, time in
            guard let self else { return }
            let peak = Self.peak(buffer)
            self.lock.lock(); self.renderCount &+= 1; self.masterPeak = (max(self.masterPeak.0, peak.0), max(self.masterPeak.1, peak.1)); self.lock.unlock()
            self.onProgramAudio?(AudioSample(buffer: buffer, time: time))
        }
        engine.mainMixerNode.outputVolume = 0 // silent on this Mac until monitoring is turned on
        // macOS stops the engine when the output changes (headphones, HDMI, sample rate).
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in self?.restartEngine() }
        startEngine()
    }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        deviceCapture?.stop()
        engine.stop()
    }

    var isRunning: Bool { engine.isRunning }
    var engineForTesting: AVAudioEngine { engine }

    private func startEngine() {
        guard !engine.isRunning else { return }
        let output = engine.outputNode.outputFormat(forBus: 0)
        guard output.sampleRate > 0, output.channelCount > 0 else {
            engineError = "this Mac has no working sound output"
            return
        }
        engine.prepare()
        do {
            try engine.start()
            engineError = nil
        } catch {
            engineError = "macOS error \((error as NSError).code)"
        }
    }

    /// Reconnects to whatever the output is now, then starts again.
    private func restartEngine() {
        engine.stop()
        let output = engine.outputNode.outputFormat(forBus: 0)
        if output.sampleRate > 0, output.channelCount > 0 {
            engine.connect(engine.mainMixerNode, to: engine.outputNode, format: nil)
        }
        startEngine()
    }

    /// Called once a second: restarts the engine or the device if either has stopped.
    func checkHealth() {
        lock.lock(); let rendered = renderCount; lock.unlock()
        stalledChecks = rendered == lastRenderCount ? stalledChecks + 1 : 0
        lastRenderCount = rendered
        if !engine.isRunning || stalledChecks >= 3 {
            stalledChecks = 0
            restartEngine()
        }

        guard let deviceUID, let buffer = liveBuffers[.device(deviceUID)] else {
            isDeviceSilent = false
            quietChecks = 0
            return
        }
        let delivered = buffer.deliveryCount
        quietChecks = delivered == lastDeliveryCount ? quietChecks + 1 : 0
        lastDeliveryCount = delivered
        isDeviceSilent = quietChecks >= 3
        if quietChecks > 0, quietChecks % 5 == 0 { deviceCapture?.start() }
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
    
    private var processors: [AudioChannelSource: ChannelProcessor] = [:]
    private var pendingProcessing: [AudioChannelSource: ChannelProcessing] = [:]

    func setProcessing(_ source: AudioChannelSource, _ settings: ChannelProcessing) {
        lock.lock()
        pendingProcessing[source] = settings
        let processor = processors[source]
        lock.unlock()
        processor?.apply(settings)
    }

    private func detachProcessor(_ source: AudioChannelSource) {
        lock.lock(); let processor = processors.removeValue(forKey: source); lock.unlock()
        processor?.detach(from: engine)
    }

    func setChannel(_ source: AudioChannelSource, volume: Float, pan: Float) {
        lock.lock()
        pendingSettings[source] = (volume, pan)
        let mixer = channelMixers[source]
        lock.unlock()
        mixer?.outputVolume = volume
        mixer?.pan = pan
    }
    
    /// `input` is connected before the channel joins the mix, so the channel is never empty.
    private func makeChannelMixer(_ source: AudioChannelSource, input: AVAudioNode, inputFormat: AVAudioFormat) -> AVAudioMixerNode {
        let mixer = AVAudioMixerNode()
        engine.attach(mixer)
        engine.connect(input, to: mixer, format: inputFormat)
        // Tone and level sit between the channel and the mix.
        let processor = ChannelProcessor()
        processor.attach(to: engine)
        processor.connect(mixer, to: programMixer, in: engine, format: format)
        lock.lock()
        processors[source] = processor
        if let settings = pendingProcessing[source] { processor.apply(settings) }
        lock.unlock()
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
        deviceCapture?.stop()
        deviceCapture = nil
        if let old = deviceUID { detachLive(.device(old)) }
        deviceUID = uid
        lastDeliveryCount = -1
        quietChecks = 0
        isDeviceSilent = false
        guard let uid else { return }
        let capture = AudioDeviceCapture(deviceUID: uid, buffer: attachLive(.device(uid)))
        deviceCapture = capture
        capture.start()
    }

    // MARK: Live sources

    /// Adds a live source to the mix and returns the buffer its sound is written to.
    func attachLive(_ source: AudioChannelSource) -> LiveAudioBuffer {
        if let existing = liveBuffers[source] { return existing }
        let buffer = LiveAudioBuffer()
        let node = AVAudioSourceNode(format: format) { _, _, frames, list in
            buffer.read(UnsafeMutableAudioBufferListPointer(list), frames: Int(frames))
            return noErr
        }
        engine.attach(node)
        _ = makeChannelMixer(source, input: node, inputFormat: format)
        liveBuffers[source] = buffer
        liveNodes[source] = node
        startEngine()
        return buffer
    }

    func detachLive(_ source: AudioChannelSource) {
        guard let node = liveNodes.removeValue(forKey: source) else { return }
        liveBuffers[source] = nil
        lock.lock(); let mixer = channelMixers.removeValue(forKey: source); lock.unlock()
        engine.detach(node)
        if let mixer {
            mixer.removeTap(onBus: 0)
            engine.detach(mixer)
        }
        detachProcessor(source)
    }

    /// Removes NDI sources that are no longer inputs. The audio device is managed separately.
    func removeLiveSources(except keep: Set<AudioChannelSource>) {
        for source in Array(liveNodes.keys) where !keep.contains(source) {
            if case .device = source { continue }
            detachLive(source)
        }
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
            if let existing {
                // Several videos can share a channel (slide videos), so use a free input bus.
                engine.connect(node, to: existing, fromBus: 0, toBus: existing.nextAvailableInputBus, format: sourceFormat)
            } else {
                _ = makeChannelMixer(channel, input: node, inputFormat: sourceFormat)
            }
            startEngine()
        }
    }
    
    /// Node keys of slide videos (kept when input channels are cleaned up).
    var slideVideoKeys: Set<UUID> {
        lock.lock(); defer { lock.unlock() }
        return Set(videoNodes.keys.filter { key in channelMixers[.videoInput(key)] == nil })
    }
    
    func removeVideoSource(_ id: UUID) {
        lock.lock()
        let node = videoNodes.removeValue(forKey: id)
        videoRings[id] = nil
        lock.unlock()
        if let node { engine.detach(node) }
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
        for id in removed.keys { detachProcessor(.videoInput(id)) }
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
