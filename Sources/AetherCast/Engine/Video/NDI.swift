import Foundation
import CoreVideo
import AVFoundation

/// NDI® network video, loaded at runtime from the free NDI runtime (install "NDI Tools" from ndi.video).
/// The app runs normally without it; NDI features just stay unavailable.
///
/// Struct layouts follow Processing.NDI.Lib.h (NDI SDK 5/6, 64-bit). They are written as raw
/// bytes at fixed offsets because Swift doesn't guarantee C struct layout.
/// NDI® is a registered trademark of Vizrt NDI AB.
final class NDIRuntime: @unchecked Sendable {
    static let shared = NDIRuntime()
    
    let isAvailable: Bool
    let loadedPath: String?
    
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
        recvDestroy = load("NDIlib_recv_destroy", as: DestroyFn.self)
        
        isAvailable = initialize?() == true && sendCreate != nil && recvCreate != nil && findCreate != nil
        loadedPath = isAvailable ? path : nil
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
    
    func makeFinder() -> OpaquePointer? {
        guard isAvailable, let findCreate else { return nil }
        // NDIlib_find_create_t: show_local_sources @0, p_groups @8, p_extra_ips @16 (24 bytes)
        var raw = [UInt8](repeating: 0, count: 24)
        raw.withUnsafeMutableBytes { $0.storeBytes(of: true, toByteOffset: 0, as: Bool.self) }
        return raw.withUnsafeBytes { findCreate($0.baseAddress!) }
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
    
    /// Waits up to `timeoutMs` for a video frame and copies it into a new pixel buffer.
    func captureVideo(_ receiver: OpaquePointer, timeoutMs: UInt32) -> CVPixelBuffer? {
        guard let recvCapture, let recvFreeVideo else { return nil }
        var frame = [UInt8](repeating: 0, count: 72)
        let type = frame.withUnsafeMutableBytes { recvCapture(receiver, $0.baseAddress, nil, nil, timeoutMs) }
        guard type == Self.frameTypeVideo else { return nil }
        defer { frame.withUnsafeBytes { recvFreeVideo(receiver, $0.baseAddress!) } }
        
        return frame.withUnsafeBytes { p -> CVPixelBuffer? in
            let width = Int(p.load(fromByteOffset: 0, as: Int32.self))
            let height = Int(p.load(fromByteOffset: 4, as: Int32.self))
            let fourCC = p.load(fromByteOffset: 8, as: UInt32.self)
            let stride = Int(p.load(fromByteOffset: 48, as: Int32.self))
            guard width > 0, height > 0, fourCC == Self.fourCCBGRA || fourCC == Self.fourCCBGRX,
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

/// Receives one NDI source on a background thread into a FrameSource.
final class NDIReceiver: @unchecked Sendable {
    let source = FrameSource()
    private let name: String
    private var thread: Thread?
    private let lock = NSLock()
    private var running = false
    
    init(sourceName: String) { self.name = sourceName }
    
    func start() {
        lock.lock(); running = true; lock.unlock()
        let thread = Thread { [self] in
            let runtime = NDIRuntime.shared
            guard let receiver = runtime.makeReceiver(source: name) else { return }
            while isRunning {
                if let frame = runtime.captureVideo(receiver, timeoutMs: 500) { source.update(frame) }
            }
            runtime.destroyReceiver(receiver)
        }
        thread.name = "aethercast.ndi.\(name)"
        thread.qualityOfService = .userInteractive
        thread.start()
        self.thread = thread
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
