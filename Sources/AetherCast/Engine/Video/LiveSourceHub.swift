import Foundation
import AVFoundation
import ScreenCaptureKit
import AppKit
import QuartzCore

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
    private var webPages: [UUID: WebPageSource] = [:]
    /// Changes when a page needs attention or stops needing it, so tiles redraw.
    @Published private var webProblems: [UUID: String] = [:]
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

    /// Camera, screen and NDI sources with no picture coming in, by `sourceKey`.
    @Published private(set) var lostSources: Set<String> = []
    /// Goes up when a video is reloaded, so its view is made again.
    @Published private(set) var reloads: [UUID: Int] = [:]
    /// macOS only asks about screen recording once someone adds or reconnects a screen.
    private var mayAskForScreens = false
    private var observers: [NSObjectProtocol] = []
    private var healthTimer: Timer?

    public init() {
        refreshDevices()
        startNDIDiscovery()
        watchSources()
    }

    // MARK: Lost sources

    /// A source that had a picture is lost after 2 s without one. A new one gets 8 s to start.
    nonisolated static func isLost(startedAt: TimeInterval, lastFrameAt: TimeInterval?, wasLost: Bool, now: TimeInterval) -> Bool {
        if let lastFrameAt { return now - lastFrameAt >= 2 }
        return wasLost || now - startedAt > 8
    }

    private func watchSources() {
        func on(_ name: Notification.Name, _ center: NotificationCenter = .default, _ action: @escaping @MainActor (LiveSourceHub) -> Void) {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { if let self { action(self) } }
            })
        }
        // Plugged back in: pick the camera up again without anyone pressing anything.
        on(AVCaptureDevice.wasConnectedNotification) { hub in
            hub.refreshDevices()
            hub.checkSources()
            hub.restartLostCameras()
        }
        on(AVCaptureDevice.wasDisconnectedNotification) { $0.refreshDevices() }
        on(NSApplication.didChangeScreenParametersNotification) { hub in
            hub.refreshDevices()
            hub.restartLostScreens()
        }
        on(NSWorkspace.didWakeNotification, NSWorkspace.shared.notificationCenter) { $0.restartLostScreens() }

        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.checkSources()
                self?.restartLostCameras()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        healthTimer = timer
    }

    private func checkSources() {
        let now = CACurrentMediaTime()
        var lost = Set<String>()
        for (id, capture) in cameraCaptures {
            let key = "camera:" + id
            if Self.isLost(startedAt: capture.startedAt, lastFrameAt: capture.source.lastFrameAt,
                           wasLost: lostSources.contains(key), now: now) { lost.insert(key) }
        }
        // A screen where nothing moves sends no frames, so only a stopped capture counts.
        for (id, capture) in screenCaptures where capture.isStopped { lost.insert("screen:" + id) }
        for (name, receiver) in ndiReceivers where !receiver.status.isConnected {
            let key = "ndi:" + name
            if receiver.source.lastFrameAt != nil || lostSources.contains(key) || now - receiver.startedAt > 8 { lost.insert(key) }
        }
        if lost != lostSources { lostSources = lost }
        let problems = webPages.compactMapValues(\.problem)
        if problems != webProblems { webProblems = problems }
    }

    /// Cameras that are plugged in but silent get another try every 8 s.
    private func restartLostCameras() {
        guard cameraAccess == .authorized else { return }
        for (id, capture) in cameraCaptures
        where lostSources.contains("camera:" + id) && cameras.contains(where: { $0.id == id })
            && CACurrentMediaTime() - capture.startedAt > 8 {
            capture.restart()
        }
    }

    /// Screens that stopped by themselves (sleep, unplugged). One stopped by a person stays stopped.
    private func restartLostScreens() {
        for (id, capture) in screenCaptures
        where capture.isStopped && !capture.wasStoppedByPerson && displays.contains(where: { $0.id == id }) {
            restartScreen(id)
        }
    }

    private func sourceKey(_ input: VideoInput) -> String? {
        switch input.type {
        case .camera: return (input.deviceID ?? cameras.first(where: \.isDefault)?.id ?? cameras.first?.id).map { "camera:" + $0 }
        case .screen: return (input.deviceID ?? displays.first?.id).map { "screen:" + $0 }
        case .ndi: return input.deviceID.map { "ndi:" + $0 }
        default: return nil
        }
    }

    /// Why this input has no picture, or nil when it's fine.
    func problem(for input: VideoInput) -> String? {
        switch input.type {
        case .camera:
            if cameraAccess == .denied || cameraAccess == .restricted { return "Camera access is off" }
            guard let key = sourceKey(input), lostSources.contains(key) else { return nil }
            return cameras.contains { "camera:" + $0.id == key } ? "No picture" : "Camera unplugged"
        case .screen:
            guard let key = sourceKey(input), lostSources.contains(key) else { return nil }
            return CGPreflightScreenCaptureAccess() ? "Screen stopped" : "Screen recording is off"
        case .ndi:
            guard isNDIAvailable, let key = sourceKey(input), lostSources.contains(key) else { return nil }
            return "Not connected"
        case .webUrl:
            return webProblems[input.id]
        default:
            return nil
        }
    }

    static func canReconnect(_ type: InputType) -> Bool {
        [.camera, .screen, .ndi, .webUrl, .videoFile].contains(type)
    }

    /// Opens an input's source again. The input keeps its place, name and settings, and
    /// Program holds its last frame until the new picture arrives.
    func reconnect(_ input: VideoInput) {
        refreshDevices()
        switch input.type {
        case .camera:
            if cameraAccess == .notDetermined { requestCameraAccess(); return }
            guard cameraAccess == .authorized, let key = sourceKey(input) else { return }
            let id = String(key.dropFirst("camera:".count))
            cameraCapture(id).restart()
        case .screen:
            mayAskForScreens = true
            guard let key = sourceKey(input) else { return }
            restartScreen(String(key.dropFirst("screen:".count)))
        case .ndi:
            startNDIDiscovery() // looks at the network afresh too
            guard let name = input.deviceID, isNDIAvailable else { return }
            guard let old = ndiReceivers[name] else { _ = ndiReceiver(name); return }
            let new = NDIReceiver(sourceName: name, source: old.source)
            new.setAudioTargets(old.audioTargets)
            old.stop()
            ndiReceivers[name] = new
            new.start()
        case .videoFile:
            VideoPlayerEngine.shared.reload(input.id)
            reloads[input.id, default: 0] += 1
        case .webUrl:
            webPages[input.id]?.reload()
            checkSources()
        default:
            break
        }
    }

    /// Brings a web page's own window forward, to answer a question, sign in or skip an ad.
    func openPage(_ input: VideoInput) {
        _ = source(for: input)
        webPages[input.id]?.open()
        checkSources()
    }

    /// Web pages are heard from this Mac only while they're live.
    func setWebOnAir(_ inputs: [VideoInput]) {
        let heard = Set(inputs.filter { !$0.isMuted }.map(\.id))
        for (id, page) in webPages { page.isHeard = heard.contains(id) }
    }

    /// Call when someone adds a screen: from then on macOS may ask about screen recording.
    func allowAskingForScreens() { mayAskForScreens = true }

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
        
        // From AppKit, not ScreenCaptureKit: asking that one for the list makes macOS show its
        // screen recording question, even to churches that never show a screen.
        displays = NSScreen.screens.compactMap { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
            return DiscoveredDisplay(id: "display:\(number.uint32Value)", name: screen.localizedName,
                                     width: Int(screen.frame.width), height: Int(screen.frame.height))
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
        case .webUrl:
            guard let link = input.webURLString, !link.isEmpty else { return nil }
            return webPage(input.id, link: link, name: input.name).source
        default:
            return nil
        }
    }

    private func webPage(_ id: UUID, link: String, name: String) -> WebPageSource {
        if let existing = webPages[id] {
            if existing.link == link { return existing }
            existing.close()
        }
        let page = WebPageSource(link: link, name: name)
        webPages[id] = page
        return page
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
            case .webUrl: _ = source(for: input)
            default: break
            }
        }
        let pages = Set(inputs.filter { $0.type == .webUrl && $0.webURLString?.isEmpty == false }.map(\.id))
        for (id, page) in webPages where !pages.contains(id) {
            page.close(); webPages[id] = nil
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
        startScreen(capture)
        return capture
    }

    private func restartScreen(_ id: String) {
        let old = screenCaptures[id]
        old?.stop()
        let new = ScreenCapture(displayKey: id, source: old?.source ?? FrameSource())
        screenCaptures[id] = new
        startScreen(new)
    }

    private func startScreen(_ capture: ScreenCapture) {
        // Opening a saved service must not bring up macOS's question by itself.
        guard mayAskForScreens || CGPreflightScreenCaptureAccess() else {
            capture.markStopped()
            return
        }
        capture.start { [weak self] error in
            let message = error.map { _ in
                CGPreflightScreenCaptureAccess() ? "The screen couldn't be opened. Try Reconnect."
                    : "Screen recording is off. Turn on AetherCast in System Settings → Privacy & Security → Screen & System Audio Recording, then reopen the app."
            }
            Task { @MainActor in
                self?.screenCaptureError = message
                self?.checkSources()
            }
        }
    }
}

// MARK: - Camera

/// One capture session for one camera device. Frames go straight into its FrameSource.
final class CameraCapture: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    let source = FrameSource()
    private let deviceID: String
    private let session = AVCaptureSession()
    /// When it was last opened. Main thread only.
    private(set) var startedAt = CACurrentMediaTime()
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
    
    /// Lets go of the camera and opens it again, for one that was unplugged or stopped sending.
    func restart() {
        startedAt = CACurrentMediaTime()
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.outputs.forEach(session.removeOutput)
            session.commitConfiguration()
            isConfigured = false
        }
        start()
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
    let source: FrameSource
    private let displayKey: String
    private let lock = NSLock()
    private var stream: SCStream?
    private var stopped = false
    private var stoppedByPerson = false
    private let queue = DispatchQueue(label: "aethercast.screen", qos: .userInteractive)
    
    init(displayKey: String, source: FrameSource = FrameSource()) {
        self.displayKey = displayKey
        self.source = source
    }

    var isStopped: Bool { lock.withLock { stopped } }
    /// Stopped from the menu bar, so it must not start again by itself.
    var wasStoppedByPerson: Bool { lock.withLock { stoppedByPerson } }
    func markStopped() { lock.withLock { stopped = true } }

    /// `onResult` gets nil once the picture is running, or what went wrong.
    func start(onResult: @escaping @Sendable (Error?) -> Void) {
        let displayID = UInt32(displayKey.replacingOccurrences(of: "display:", with: "")) ?? CGMainDisplayID()
        Task {
            do {
                let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
                guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else { throw CocoaError(.featureUnsupported) }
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
                // Removed or reconnected while it was opening.
                let isWanted = lock.withLock {
                    if !stopped { self.stream = stream }
                    return !stopped
                }
                guard isWanted else { try? await stream.stopCapture(); return }
                onResult(nil)
            } catch {
                markStopped()
                onResult(error)
            }
        }
    }
    
    func stop() {
        let stream = lock.withLock {
            defer { self.stream = nil }
            stopped = true
            return self.stream
        }
        Task { try? await stream?.stopCapture() }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        lock.withLock {
            stopped = true
            stoppedByPerson = (error as? SCStreamError)?.code == .userStopped
            self.stream = nil
        }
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
