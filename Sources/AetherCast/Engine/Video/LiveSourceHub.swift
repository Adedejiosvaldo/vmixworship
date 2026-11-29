import Foundation
import AVFoundation
import ScreenCaptureKit
import AppKit

public struct DiscoveredCamera: Identifiable, Hashable, Sendable {
    public let id: String          // AVCaptureDevice.uniqueID
    public let localizedName: String
    public let isDefault: Bool
}

public struct DiscoveredDisplay: Identifiable, Hashable, Sendable {
    public let id: String          // "display:<CGDirectDisplayID>"
    public let name: String
    public let width: Int
    public let height: Int
}

/// Owns live capture: one session per camera device and one ScreenCaptureKit stream per display.
/// Inputs that point at the same device share a capture. Captures stop when no input uses them.
@MainActor
public final class LiveSourceHub: ObservableObject {
    public static let shared = LiveSourceHub()
    
    @Published public private(set) var cameras: [DiscoveredCamera] = []
    @Published public private(set) var displays: [DiscoveredDisplay] = []
    @Published public private(set) var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
    /// Set when macOS refused screen recording; shown on screen inputs.
    @Published public private(set) var screenCaptureError: String?
    /// NDI sources seen on the network (empty if the NDI runtime isn't installed).
    @Published public private(set) var ndiSources: [String] = []
    public var isNDIAvailable: Bool { NDIRuntime.shared.isAvailable }
    
    private var cameraCaptures: [String: CameraCapture] = [:]
    private var screenCaptures: [String: ScreenCapture] = [:]
    private var ndiReceivers: [String: NDIReceiver] = [:]
    private var ndiFinder: OpaquePointer?
    private var ndiTimer: Timer?
    
    /// IP addresses of cameras that don't appear by themselves, separated by commas. Saved.
    @Published public var ndiAddresses = UserDefaults.standard.string(forKey: "ndi.extraAddresses") ?? "" {
        didSet {
            guard ndiAddresses != oldValue else { return }
            UserDefaults.standard.set(ndiAddresses, forKey: "ndi.extraAddresses")
            startNDIDiscovery()
        }
    }

    public init() {
        refreshDevices()
        startNDIDiscovery()
    }

    /// "cam1 10.0.0.5; 10.0.0.6," → "10.0.0.5,10.0.0.6". Anything that isn't an IPv4 address is dropped.
    nonisolated static func cleanAddresses(_ text: String) -> String {
        text.components(separatedBy: CharacterSet(charactersIn: ",; \n\t")).filter { part in
            let numbers = part.split(separator: ".", omittingEmptySubsequences: false)
            return numbers.count == 4 && numbers.allSatisfy { UInt8($0) != nil }
        }.joined(separator: ",")
    }

    /// "Connected · 1920 × 1080 · 30 fps", or why there's no picture yet.
    func ndiStatusText(_ name: String) -> String {
        guard isNDIAvailable else { return "NDI isn't installed" }
        guard let status = ndiReceivers[name]?.status, status.isConnected else { return "Not connected. Check that the camera is on." }
        guard status.width > 0, status.fps > 0 else { return "Connected. Waiting for a picture…" }
        return "Connected · \(status.width) × \(status.height) · \(status.fps) fps · \(status.hasAudio ? "with sound" : "no sound")"
    }
    
    /// Polls the network for NDI sources every 2 s.
    private func startNDIDiscovery() {
        guard NDIRuntime.shared.isAvailable,
              let finder = NDIRuntime.shared.makeFinder(extraAddresses: Self.cleanAddresses(ndiAddresses)) else { return }
        ndiTimer?.invalidate()
        if let old = ndiFinder { NDIRuntime.shared.destroyFinder(old) }
        ndiFinder = finder
        let timer = Timer(timeInterval: 2, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let finder = self.ndiFinder else { return }
                let found = NDIRuntime.shared.currentSources(finder)
                if found != self.ndiSources { self.ndiSources = found }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        ndiTimer = timer
    }
    
    // MARK: Discovery
    
    public func refreshDevices() {
        let session = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera, .deskViewCamera],
            mediaType: .video, position: .unspecified
        )
        let defaultID = AVCaptureDevice.default(for: .video)?.uniqueID
        cameras = session.devices.map {
            DiscoveredCamera(id: $0.uniqueID, localizedName: $0.localizedName, isDefault: $0.uniqueID == defaultID)
        }
        cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
        
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                let screens = NSScreen.screens
                self.displays = content.displays.enumerated().map { index, display in
                    let name = screens.first {
                        ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == display.displayID
                    }?.localizedName ?? "Display \(index + 1)"
                    return DiscoveredDisplay(id: "display:\(display.displayID)", name: name, width: display.width, height: display.height)
                }
                self.screenCaptureError = nil
            } catch {
                self.displays = []
                self.screenCaptureError = "Screen recording isn't allowed. Turn on AetherCast in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen the app."
            }
        }
    }
    
    public func requestCameraAccess() {
        AVCaptureDevice.requestAccess(for: .video) { _ in
            Task { @MainActor in
                LiveSourceHub.shared.cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
                LiveSourceHub.shared.syncCaptures(inputs: AppState.shared.inputs)
            }
        }
    }
    
    // MARK: Sources
    
    /// The live frames for a camera or screen input, starting its capture if needed.
    public func source(for input: VideoInput) -> FrameSource? {
        switch input.type {
        case .camera:
            guard let id = input.deviceID ?? cameras.first(where: \.isDefault)?.id ?? cameras.first?.id else { return nil }
            return cameraCapture(id).source
        case .screen:
            guard let id = input.deviceID ?? displays.first?.id else { return nil }
            return screenCapture(id).source
        case .ndi:
            guard let name = input.deviceID, NDIRuntime.shared.isAvailable else { return nil }
            return ndiReceiver(name).source
        default:
            return nil
        }
    }
    
    private func ndiReceiver(_ name: String) -> NDIReceiver {
        if let existing = ndiReceivers[name] { return existing }
        let receiver = NDIReceiver(sourceName: name)
        receiver.start()
        ndiReceivers[name] = receiver
        return receiver
    }
    
    /// Starts captures used by `inputs` and stops the rest.
    public func syncCaptures(inputs: [VideoInput]) {
        var usedCameras = Set<String>(), usedScreens = Set<String>(), usedNDI = Set<String>()
        var ndiAudio: [String: [LiveAudioBuffer]] = [:]
        for input in inputs {
            switch input.type {
            case .camera:
                if let id = input.deviceID ?? cameras.first(where: \.isDefault)?.id ?? cameras.first?.id {
                    usedCameras.insert(id); _ = cameraCapture(id)
                }
            case .screen:
                if let id = input.deviceID ?? displays.first?.id {
                    usedScreens.insert(id); _ = screenCapture(id)
                }
            case .ndi:
                if let name = input.deviceID, NDIRuntime.shared.isAvailable {
                    usedNDI.insert(name); _ = ndiReceiver(name)
                    ndiAudio[name, default: []].append(AudioMixerEngine.shared.liveBuffer(inputID: input.id))
                }
            default: break
            }
        }
        for (id, capture) in cameraCaptures where !usedCameras.contains(id) {
            capture.stop(); cameraCaptures[id] = nil
        }
        for (id, capture) in screenCaptures where !usedScreens.contains(id) {
            capture.stop(); screenCaptures[id] = nil
        }
        for (name, receiver) in ndiReceivers where !usedNDI.contains(name) {
            receiver.stop(); ndiReceivers[name] = nil
        }
        for (name, receiver) in ndiReceivers { receiver.setAudioTargets(ndiAudio[name] ?? []) }
    }
    
    private func cameraCapture(_ id: String) -> CameraCapture {
        if let existing = cameraCaptures[id] { return existing }
        let capture = CameraCapture(deviceID: id)
        cameraCaptures[id] = capture
        if cameraAccess == .authorized {
            capture.start()
        } else if cameraAccess == .notDetermined {
            requestCameraAccess()
        }
        return capture
    }
    
    private func screenCapture(_ id: String) -> ScreenCapture {
        if let existing = screenCaptures[id] { return existing }
        let capture = ScreenCapture(displayKey: id)
        screenCaptures[id] = capture
        capture.start { [weak self] error in
            Task { @MainActor in
                self?.screenCaptureError = "Screen capture failed: \(error.localizedDescription). Allow AetherCast in System Settings → Privacy & Security → Screen & System Audio Recording."
            }
        }
        return capture
    }
}

// MARK: - Camera

/// One capture session for one camera device. Frames go straight into its FrameSource.
final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let source = FrameSource()
    private let deviceID: String
    private let session = AVCaptureSession()
    private let queue: DispatchQueue
    private var isConfigured = false
    
    init(deviceID: String) {
        self.deviceID = deviceID
        self.queue = DispatchQueue(label: "aethercast.camera.\(deviceID)", qos: .userInteractive)
    }
    
    func start() {
        queue.async { [self] in
            if !isConfigured {
                guard let device = AVCaptureDevice(uniqueID: deviceID),
                      let input = try? AVCaptureDeviceInput(device: device) else { return }
                session.beginConfiguration()
                session.sessionPreset = .high
                if session.canAddInput(input) { session.addInput(input) }
                let output = AVCaptureVideoDataOutput()
                output.videoSettings = [
                    kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                    kCVPixelBufferIOSurfacePropertiesKey as String: [:] as [String: Any]
                ]
                output.alwaysDiscardsLateVideoFrames = true
                output.setSampleBufferDelegate(self, queue: queue)
                if session.canAddOutput(output) { session.addOutput(output) }
                session.commitConfiguration()
                isConfigured = true
            }
            if !session.isRunning { session.startRunning() }
        }
    }
    
    func stop() {
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
    }
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        if let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) {
            source.update(buffer)
        }
    }
}

// MARK: - Screen

/// ScreenCaptureKit stream of one display at 30 fps.
final class ScreenCapture: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let source = FrameSource()
    private let displayKey: String
    private var stream: SCStream?
    private let queue = DispatchQueue(label: "aethercast.screen", qos: .userInteractive)
    
    init(displayKey: String) {
        self.displayKey = displayKey
    }
    
    func start(onError: @escaping @Sendable (Error) -> Void) {
        let displayID = UInt32(displayKey.replacingOccurrences(of: "display:", with: "")) ?? CGMainDisplayID()
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else { return }
                // Don't capture our own windows (avoids an infinite mirror of the switcher).
                let ownWindows = content.windows.filter { $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier }
                let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
                let config = SCStreamConfiguration()
                let scale = min(1, 1920.0 / Double(display.width))
                config.width = Int(Double(display.width) * scale) * 2 / 2
                config.height = Int(Double(display.height) * scale) * 2 / 2
                config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
                config.pixelFormat = kCVPixelFormatType_32BGRA
                config.showsCursor = true
                config.queueDepth = 4
                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
                try await stream.startCapture()
                self.stream = stream
            } catch {
                onError(error)
            }
        }
    }
    
    func stop() {
        let stream = self.stream
        self.stream = nil
        Task { try? await stream?.stopCapture() }
    }
    
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen, sampleBuffer.isValid,
              let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
              let statusRaw = attachments.first?[.status] as? Int,
              SCFrameStatus(rawValue: statusRaw) == .complete,
              let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        source.update(buffer)
    }
}
