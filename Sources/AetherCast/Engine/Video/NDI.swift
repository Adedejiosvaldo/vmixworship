import Foundation
import QuartzCore
import CoreVideo
import AVFoundation

/// NDI® network video, loaded at runtime from NDI's free library (`downloadURL`), which installs
/// to /usr/local/lib. NDI Tools alone isn't enough: its copy is private to its own apps.
/// The app runs normally without it; NDI features just stay unavailable.
///
/// Receiving covers NDI|HX (HX1, HX2 and HX3) as well as full NDI: the library decodes H.264 and
/// H.265 itself and hands over ordinary frames. Sending is full NDI only. Sending HX needs
/// NDI's paid Advanced SDK licence.
///
/// Struct layouts follow Processing.NDI.Lib.h (NDI SDK 5/6, 64-bit). They are written as raw
/// bytes at fixed offsets because Swift doesn't guarantee C struct layout.
/// NDI® is a registered trademark of Vizrt NDI AB.
final class NDIRuntime: @unchecked Sendable {
    static let shared = NDIRuntime()
    
    let isAvailable: Bool
    let loadedPath: String?
    /// e.g. "6.3.2.0"
    let version: String?

    static let downloadURL = URL(string: "http://ndi.link/NDIRedistV6Apple")!
    static let websiteURL = URL(string: "https://ndi.video")!
    static let trademark = "NDI® is a registered trademark of Vizrt NDI AB."

    private typealias VersionFn = @convention(c) () -> UnsafePointer<CChar>?
    private typealias ConnectionsFn = @convention(c) (OpaquePointer) -> Int32
    private typealias InitFn = @convention(c) () -> Bool
    private typealias SendCreateFn = @convention(c) (UnsafeRawPointer) -> OpaquePointer?
    private typealias SendVideoFn = @convention(c) (OpaquePointer, UnsafeRawPointer) -> Void
    private typealias SendAudioFn = @convention(c) (OpaquePointer, UnsafeRawPointer) -> Void
    private typealias DestroyFn = @convention(c) (OpaquePointer) -> Void
    private typealias FindCreateFn = @convention(c) (UnsafeRawPointer?) -> OpaquePointer?
    private typealias FindSourcesFn = @convention(c) (OpaquePointer, UnsafeMutablePointer<UInt32>) -> UnsafeRawPointer?
    private typealias RecvCreateFn = @convention(c) (UnsafeRawPointer) -> OpaquePointer?
    private typealias RecvCaptureFn = @convention(c) (OpaquePointer, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UInt32) -> Int32
    private typealias RecvFreeVideoFn = @convention(c) (OpaquePointer, UnsafeRawPointer) -> Void
    
    private var sendCreate: SendCreateFn?
    private var sendVideo: SendVideoFn?
    private var sendAudio: SendAudioFn?
    private var sendDestroy: DestroyFn?
    private var findCreate: FindCreateFn?
    private var findSources: FindSourcesFn?
    private var findDestroy: DestroyFn?
    private var recvCreate: RecvCreateFn?
    private var recvCapture: RecvCaptureFn?
    private var recvFreeVideo: RecvFreeVideoFn?
    private var recvFreeAudio: RecvFreeVideoFn?
    private var recvConnections: ConnectionsFn?
    private var recvDestroy: DestroyFn?
    
    private init() {
        var candidates: [String] = []
        for key in ["NDI_RUNTIME_DIR_V6", "NDI_RUNTIME_DIR_V5"] {
            if let dir = ProcessInfo.processInfo.environment[key] { candidates.append("\(dir)/libndi.dylib") }
        }
        if let frameworks = Bundle.main.privateFrameworksPath { candidates.append("\(frameworks)/libndi.dylib") }
        candidates += ["/Library/NDI SDK for Apple/lib/macOS/libndi.dylib", "/usr/local/lib/libndi.dylib", "libndi.dylib"]
        
        var handle: UnsafeMutableRawPointer?
        var path: String?
        for candidate in candidates {
            if let h = dlopen(candidate, RTLD_NOW | RTLD_LOCAL) { handle = h; path = candidate; break }
        }
        func load<T>(_ name: String, as: T.Type) -> T? {
            guard let handle, let symbol = dlsym(handle, name) else { return nil }
            return unsafeBitCast(symbol, to: T.self)
        }
        let initialize = load("NDIlib_initialize", as: InitFn.self)
        sendCreate = load("NDIlib_send_create", as: SendCreateFn.self)
        sendVideo = load("NDIlib_send_send_video_v2", as: SendVideoFn.self)
        sendAudio = load("NDIlib_send_send_audio_v2", as: SendAudioFn.self)
        sendDestroy = load("NDIlib_send_destroy", as: DestroyFn.self)
        findCreate = load("NDIlib_find_create_v2", as: FindCreateFn.self)
        findSources = load("NDIlib_find_get_current_sources", as: FindSourcesFn.self)
        findDestroy = load("NDIlib_find_destroy", as: DestroyFn.self)
        recvCreate = load("NDIlib_recv_create_v3", as: RecvCreateFn.self)
        recvCapture = load("NDIlib_recv_capture_v2", as: RecvCaptureFn.self)
        recvFreeVideo = load("NDIlib_recv_free_video_v2", as: RecvFreeVideoFn.self)
        recvFreeAudio = load("NDIlib_recv_free_audio_v2", as: RecvFreeVideoFn.self)
        recvConnections = load("NDIlib_recv_get_no_connections", as: ConnectionsFn.self)
        recvDestroy = load("NDIlib_recv_destroy", as: DestroyFn.self)
        
        isAvailable = initialize?() == true && sendCreate != nil && recvCreate != nil && findCreate != nil
        loadedPath = isAvailable ? path : nil
        // "NDI SDK APPLE 12:49:04 Apr 13 2026 6.3.2.0" → "6.3.2.0"
        version = isAvailable ? load("NDIlib_version", as: VersionFn.self)?().flatMap {
            String(cString: $0).split(separator: " ").last.map(String.init)
        } : nil
    }
    
    // MARK: Constants
    
    private static func fourCC(_ s: String) -> UInt32 {
        s.utf8.enumerated().reduce(0) { $0 | UInt32($1.element) << (8 * UInt32($1.offset)) }
    }
    static let fourCCBGRA = fourCC("BGRA")
    static let fourCCBGRX = fourCC("BGRX")
    static let fourCCFLTP = fourCC("FLTp")
    private static let frameFormatProgressive: Int32 = 1
    private static let timecodeSynthesize = Int64.max
    private static let frameTypeVideo: Int32 = 1
    private static let frameTypeAudio: Int32 = 2
    private static let colorFormatBGRXBGRA: Int32 = 0
    private static let bandwidthHighest: Int32 = 100
    
    // MARK: Sending
    
    func makeSender(name: String) -> OpaquePointer? {
        guard isAvailable, let sendCreate else { return nil }
        return name.withCString { cName in
            // NDIlib_send_create_t: p_ndi_name @0, p_groups @8, clock_video @16, clock_audio @17 (24 bytes)
            var raw = [UInt8](repeating: 0, count: 24)
            raw.withUnsafeMutableBytes { p in
                p.storeBytes(of: cName, toByteOffset: 0, as: UnsafePointer<CChar>.self)
                p.storeBytes(of: false, toByteOffset: 16, as: Bool.self) // our compositor sets the pace
                p.storeBytes(of: false, toByteOffset: 17, as: Bool.self)
            }
            return raw.withUnsafeBytes { sendCreate($0.baseAddress!) }
        }
    }
    
    func send(video pixelBuffer: CVPixelBuffer, fps: Int, sender: OpaquePointer) {
        guard let sendVideo else { return }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }
        guard let data = CVPixelBufferGetBaseAddress(pixelBuffer) else { return }
        // NDIlib_video_frame_v2_t (72 bytes)
        var raw = [UInt8](repeating: 0, count: 72)
        raw.withUnsafeMutableBytes { p in
            p.storeBytes(of: Int32(CVPixelBufferGetWidth(pixelBuffer)), toByteOffset: 0, as: Int32.self)
            p.storeBytes(of: Int32(CVPixelBufferGetHeight(pixelBuffer)), toByteOffset: 4, as: Int32.self)
            p.storeBytes(of: Self.fourCCBGRA, toByteOffset: 8, as: UInt32.self)
            p.storeBytes(of: Int32(fps), toByteOffset: 12, as: Int32.self)
            p.storeBytes(of: Int32(1), toByteOffset: 16, as: Int32.self)
            p.storeBytes(of: Float(16.0 / 9.0), toByteOffset: 20, as: Float.self)
            p.storeBytes(of: Self.frameFormatProgressive, toByteOffset: 24, as: Int32.self)
            p.storeBytes(of: Self.timecodeSynthesize, toByteOffset: 32, as: Int64.self)
            p.storeBytes(of: data, toByteOffset: 40, as: UnsafeMutableRawPointer.self)
            p.storeBytes(of: Int32(CVPixelBufferGetBytesPerRow(pixelBuffer)), toByteOffset: 48, as: Int32.self)
        }
        raw.withUnsafeBytes { sendVideo(sender, $0.baseAddress!) }
    }
    
    func send(audio buffer: AVAudioPCMBuffer, sender: OpaquePointer) {
        guard let sendAudio, let channels = buffer.floatChannelData else { return }
        let frames = Int(buffer.frameLength), count = Int(buffer.format.channelCount)
        guard frames > 0 else { return }
        // NDI wants planar float with all channels in one block.
        var planar = [Float](repeating: 0, count: frames * count)
        for c in 0..<count { for i in 0..<frames { planar[c * frames + i] = channels[c][i] } }
        planar.withUnsafeMutableBufferPointer { samples in
            // NDIlib_audio_frame_v2_t (56 bytes)
            var raw = [UInt8](repeating: 0, count: 56)
            raw.withUnsafeMutableBytes { p in
                p.storeBytes(of: Int32(buffer.format.sampleRate), toByteOffset: 0, as: Int32.self)
                p.storeBytes(of: Int32(count), toByteOffset: 4, as: Int32.self)
                p.storeBytes(of: Int32(frames), toByteOffset: 8, as: Int32.self)
                p.storeBytes(of: Self.timecodeSynthesize, toByteOffset: 16, as: Int64.self)
                p.storeBytes(of: samples.baseAddress!, toByteOffset: 24, as: UnsafeMutablePointer<Float>.self)
                p.storeBytes(of: Int32(frames * 4), toByteOffset: 32, as: Int32.self)
            }
            raw.withUnsafeBytes { sendAudio(sender, $0.baseAddress!) }
        }
    }
    
    func destroySender(_ sender: OpaquePointer) { sendDestroy?(sender) }
    
    // MARK: Finding and receiving
    
    /// `extraAddresses`: comma-separated IP addresses to ask directly, for networks that block discovery.
    func makeFinder(extraAddresses: String = "") -> OpaquePointer? {
        guard isAvailable, let findCreate else { return nil }
        return extraAddresses.withCString { addresses in
            // NDIlib_find_create_t: show_local_sources @0, p_groups @8, p_extra_ips @16 (24 bytes)
            var raw = [UInt8](repeating: 0, count: 24)
            raw.withUnsafeMutableBytes { p in
                p.storeBytes(of: true, toByteOffset: 0, as: Bool.self)
                if !extraAddresses.isEmpty { p.storeBytes(of: addresses, toByteOffset: 16, as: UnsafePointer<CChar>.self) }
            }
            return raw.withUnsafeBytes { findCreate($0.baseAddress!) }
        }
    }
    
    func currentSources(_ finder: OpaquePointer) -> [String] {
        guard let findSources else { return [] }
        var count: UInt32 = 0
        guard let list = findSources(finder, &count) else { return [] }
        // NDIlib_source_t: p_ndi_name @0, p_url_address @8 (16 bytes)
        return (0..<Int(count)).compactMap { i in
            list.load(fromByteOffset: i * 16, as: UnsafePointer<CChar>?.self).map { String(cString: $0) }
        }
    }
    
    func destroyFinder(_ finder: OpaquePointer) { findDestroy?(finder) }
    
    func makeReceiver(source name: String) -> OpaquePointer? {
        guard isAvailable, let recvCreate else { return nil }
        return name.withCString { cName in
            "AetherCast".withCString { recvName in
                // NDIlib_recv_create_v3_t: source(name @0, url @8), color_format @16, bandwidth @20,
                // allow_video_fields @24, p_ndi_recv_name @32 (40 bytes)
                var raw = [UInt8](repeating: 0, count: 40)
                raw.withUnsafeMutableBytes { p in
                    p.storeBytes(of: cName, toByteOffset: 0, as: UnsafePointer<CChar>.self)
                    p.storeBytes(of: Self.colorFormatBGRXBGRA, toByteOffset: 16, as: Int32.self)
                    p.storeBytes(of: Self.bandwidthHighest, toByteOffset: 20, as: Int32.self)
                    p.storeBytes(of: false, toByteOffset: 24, as: Bool.self)
                    p.storeBytes(of: recvName, toByteOffset: 32, as: UnsafePointer<CChar>.self)
                }
                return raw.withUnsafeBytes { recvCreate($0.baseAddress!) }
            }
        }
    }
    
    enum Frame {
        case video(CVPixelBuffer)
        case audio(AVAudioPCMBuffer)
    }

    func isConnected(_ receiver: OpaquePointer) -> Bool { (recvConnections?(receiver) ?? 0) > 0 }

    /// Waits up to `timeoutMs` for a picture or some sound, and copies it.
    func capture(_ receiver: OpaquePointer, timeoutMs: UInt32) -> Frame? {
        guard let recvCapture, let recvFreeVideo else { return nil }
        var video = [UInt8](repeating: 0, count: 72), audio = [UInt8](repeating: 0, count: 56)
        let wantsAudio = recvFreeAudio != nil
        let type = video.withUnsafeMutableBytes { v in
            audio.withUnsafeMutableBytes { a in
                recvCapture(receiver, v.baseAddress, wantsAudio ? a.baseAddress : nil, nil, timeoutMs)
            }
        }
        switch type {
        case Self.frameTypeVideo:
            defer { video.withUnsafeBytes { recvFreeVideo(receiver, $0.baseAddress!) } }
            return Self.copyVideo(video).map(Frame.video)
        case Self.frameTypeAudio:
            defer { audio.withUnsafeBytes { recvFreeAudio?(receiver, $0.baseAddress!) } }
            return Self.copyAudio(audio).map(Frame.audio)
        default:
            return nil
        }
    }

    private static func copyAudio(_ frame: [UInt8]) -> AVAudioPCMBuffer? {
        frame.withUnsafeBytes { p in
            // NDIlib_audio_frame_v2_t: planar floats, one block per channel
            let rate = p.load(fromByteOffset: 0, as: Int32.self)
            let channels = Int(p.load(fromByteOffset: 4, as: Int32.self))
            let frames = Int(p.load(fromByteOffset: 8, as: Int32.self))
            let stride = Int(p.load(fromByteOffset: 32, as: Int32.self))
            guard rate > 0, channels > 0, frames > 0, stride >= frames * 4,
                  let data = p.load(fromByteOffset: 24, as: UnsafeRawPointer?.self),
                  let format = AVAudioFormat(standardFormatWithSampleRate: Double(rate), channels: AVAudioChannelCount(min(2, channels))),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames)),
                  let out = buffer.floatChannelData else { return nil }
            buffer.frameLength = buffer.frameCapacity
            // NDI's full level is +4 dBu, with 20 dB of headroom above it, so 1.0 is not its maximum.
            // Passed through as is, which is how other NDI software treats it.
            for c in 0..<Int(format.channelCount) { memcpy(out[c], data + c * stride, frames * 4) }
            return buffer
        }
    }

    private static func copyVideo(_ frame: [UInt8]) -> CVPixelBuffer? {
        return frame.withUnsafeBytes { p -> CVPixelBuffer? in
            let width = Int(p.load(fromByteOffset: 0, as: Int32.self))
            let height = Int(p.load(fromByteOffset: 4, as: Int32.self))
            let fourCC = p.load(fromByteOffset: 8, as: UInt32.self)
            let stride = Int(p.load(fromByteOffset: 48, as: Int32.self))
            guard width > 0, height > 0, fourCC == fourCCBGRA || fourCC == fourCCBGRX,
                  let data = p.load(fromByteOffset: 40, as: UnsafeRawPointer?.self) else { return nil }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA,
                                [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary, &buffer)
            guard let buffer else { return nil }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let dest = CVPixelBufferGetBaseAddress(buffer) {
                let destStride = CVPixelBufferGetBytesPerRow(buffer)
                for row in 0..<height {
                    memcpy(dest + row * destStride, data + row * stride, min(stride, destStride, width * 4))
                }
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            return buffer
        }
    }
    
    func destroyReceiver(_ receiver: OpaquePointer) { recvDestroy?(receiver) }
}

/// Receives one NDI or NDI|HX source on a background thread: pictures into a FrameSource,
/// sound into each mixer channel that uses it.
final class NDIReceiver: @unchecked Sendable {
    struct Status: Equatable {
        var isConnected = false
        var width = 0, height = 0, fps = 0
        var hasAudio = false
    }

    let source: FrameSource
    let startedAt = CACurrentMediaTime()
    private let name: String
    private let lock = NSLock()
    private var running = false
    private var targets: [LiveAudioBuffer] = []
    private var currentStatus = Status()
    private var converter: AVAudioConverter?

    /// Pass the old receiver's source to reconnect without anything on screen changing.
    init(sourceName: String, source: FrameSource = FrameSource()) {
        self.name = sourceName
        self.source = source
    }

    var status: Status { lock.lock(); defer { lock.unlock() }; return currentStatus }
    var audioTargets: [LiveAudioBuffer] { lock.lock(); defer { lock.unlock() }; return targets }
    func setAudioTargets(_ buffers: [LiveAudioBuffer]) { lock.lock(); targets = buffers; lock.unlock() }

    func start() {
        lock.lock(); running = true; lock.unlock()
        let thread = Thread { [self] in
            let runtime = NDIRuntime.shared
            guard let receiver = runtime.makeReceiver(source: name) else { return }
            var frames = 0, hasAudio = false, size = (0, 0), windowStart = Date()
            while isRunning {
                autoreleasepool {
                    switch runtime.capture(receiver, timeoutMs: 500) {
                    case .video(let buffer):
                        source.update(buffer)
                        frames += 1
                        size = (CVPixelBufferGetWidth(buffer), CVPixelBufferGetHeight(buffer))
                    case .audio(let buffer):
                        hasAudio = true
                        deliver(buffer)
                    case nil:
                        break
                    }
                }
                let elapsed = Date().timeIntervalSince(windowStart)
                if elapsed >= 1 {
                    let new = Status(isConnected: runtime.isConnected(receiver), width: size.0, height: size.1,
                                     fps: Int((Double(frames) / elapsed).rounded()), hasAudio: hasAudio)
                    lock.lock(); currentStatus = new; lock.unlock()
                    frames = 0; hasAudio = false; windowStart = Date()
                }
            }
            runtime.destroyReceiver(receiver)
        }
        thread.name = "aethercast.ndi.\(name)"
        thread.qualityOfService = .userInteractive
        thread.start()
    }

    private func deliver(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); let targets = self.targets; lock.unlock()
        guard !targets.isEmpty, let sound = at48kHz(buffer), let data = sound.floatChannelData else { return }
        for target in targets {
            target.write(frames: Int(sound.frameLength), channels: Int(sound.format.channelCount)) { data[$0][$1] }
        }
    }

    private func at48kHz(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let rate = LiveAudioBuffer.sampleRate
        guard buffer.format.sampleRate != rate else { return buffer }
        if converter?.inputFormat != buffer.format {
            converter = AVAudioFormat(standardFormatWithSampleRate: rate, channels: buffer.format.channelCount)
                .flatMap { AVAudioConverter(from: buffer.format, to: $0) }
        }
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * rate / buffer.format.sampleRate) + 64
        guard let converter, let out = AVAudioPCMBuffer(pcmFormat: converter.outputFormat, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
        converter.convert(to: out, error: nil) { _, status in
            defer { pending = nil }
            status.pointee = pending == nil ? .noDataNow : .haveData
            return pending
        }
        return out.frameLength > 0 ? out : nil
    }

    private var isRunning: Bool { lock.lock(); defer { lock.unlock() }; return running }

    func stop() { lock.lock(); running = false; lock.unlock() }
}

/// Sends Program video and audio as an NDI source.
final class NDISender: @unchecked Sendable {
    private let sender: OpaquePointer
    private let fps: Int
    private let queue = DispatchQueue(label: "aethercast.ndi.send", qos: .userInteractive)
    
    init?(name: String, fps: Int) {
        guard let sender = NDIRuntime.shared.makeSender(name: name) else { return nil }
        self.sender = sender
        self.fps = fps
    }
    
    func send(video sample: MediaSample) {
        // Send from the sample (Sendable wrapper) so the pixel buffer isn't captured directly.
        queue.async { [self] in
            guard let buffer = CMSampleBufferGetImageBuffer(sample.buffer) else { return }
            NDIRuntime.shared.send(video: buffer, fps: fps, sender: sender)
        }
    }
    
    func send(audio sample: AudioSample) {
        queue.async { [self] in NDIRuntime.shared.send(audio: sample.buffer, sender: sender) }
    }
    
    deinit {
        let sender = self.sender
        queue.sync { NDIRuntime.shared.destroySender(sender) }
    }
}
