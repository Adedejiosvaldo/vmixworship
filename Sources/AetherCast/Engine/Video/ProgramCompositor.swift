import Foundation
import SwiftUI
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import Combine

/// Anything that can supply the current frame of an input to the compositor thread.
protocol FrameProvider: AnyObject, Sendable {
    func currentImage() -> CIImage?
}

extension FrameSource: FrameProvider {}

/// Pulls the newest decoded frame from a video file's player output.
final class VideoOutputProvider: FrameProvider, @unchecked Sendable {
    let output: AVPlayerItemVideoOutput
    private let lock = NSLock()
    private var last: CVPixelBuffer?
    
    init(output: AVPlayerItemVideoOutput) { self.output = output }
    
    func currentImage() -> CIImage? {
        let time = output.itemTime(forHostTime: CACurrentMediaTime())
        lock.lock(); defer { lock.unlock() }
        if output.hasNewPixelBuffer(forItemTime: time),
           let buffer = output.copyPixelBuffer(forItemTime: time, itemTimeForDisplay: nil) {
            last = buffer
        }
        return last.map { CIImage(cvPixelBuffer: $0) }
    }
}

/// A source plus the per-input picture adjustments the compositor applies.
struct CompositorSource: @unchecked Sendable {
    let provider: FrameProvider
    var fill = false
    var zoom = 1.0, panX = 0.0, panY = 0.0
    var brightness = 0.0, contrast = 1.0, saturation = 1.0
    
    /// SwiftUI-drawn sources already include their adjustments.
    static func prerendered(_ provider: FrameProvider) -> CompositorSource {
        CompositorSource(provider: provider)
    }
}

/// Everything the compositor needs for one frame, published from the main thread.
struct CompositorState: @unchecked Sendable {
    var program: CompositorSource?
    var preview: CompositorSource?
    var tBar = 0.0
    var transition: TransitionType = .cut
    var isFTB = false
    var lowerThird: CIImage?
    var graphics: CIImage?
    var captions: CIImage?
    var pip: CompositorSource?
}

/// Builds Program frames with Core Image on a background queue and hands them to recording/streaming.
/// The main thread only publishes state changes and renders SwiftUI-only sources (slides, motion
/// backgrounds) while they are actually in use.
@MainActor
final class ProgramCompositor {
    /// Called on the compositor queue for every finished frame.
    nonisolated(unsafe) var onFrame: (@Sendable (MediaSample) -> Void)?
    
    private let size: CGSize
    private let fps: Int
    private let appState: AppState
    private let engine: CompositorEngine
    private var timer: Timer?
    private var cancellables: Set<AnyCancellable> = []
    
    // SwiftUI-rendered sources, keyed by input id.
    private var snapshotSources: [UUID: FrameSource] = [:]
    private var snapshotRenderers: [UUID: ImageRenderer<AnyView>] = [:]
    private var videoProviders: [UUID: VideoOutputProvider] = [:]
    private var stillProviders: [UUID: FrameSource] = [:]
    private var lowerThirdRenderer: ImageRenderer<AnyView>?
    private var lowerThirdDirty = true
    
    init(appState: AppState, size: CGSize, fps: Int) {
        self.appState = appState
        self.size = size
        self.fps = fps
        self.engine = CompositorEngine(size: size, fps: fps)
    }
    
    func start() {
        engine.onFrame = { [weak self] sample in self?.onFrame?(sample) }
        engine.start()
        
        // Re-render the lower third only when its content or style changes.
        appState.fusion.objectWillChange.sink { [weak self] in self?.lowerThirdDirty = true }.store(in: &cancellables)
        appState.$graphics.sink { [weak self] _ in self?.graphicsDirty = true }.store(in: &cancellables)
        ThemeStore.shared.objectWillChange.sink { [weak self] in self?.lowerThirdDirty = true }.store(in: &cancellables)
        
        // Main-thread tick: publish state and refresh SwiftUI-only sources that are on air.
        let timer = Timer(timeInterval: 1.0 / Double(fps), repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        tick()
    }
    
    func stop() {
        timer?.invalidate()
        timer = nil
        cancellables.removeAll()
        engine.stop()
    }
    
    private func tick() {
        let program = appState.programInput
        let preview = appState.tBarPosition > 0 ? appState.previewInput : nil
        let pipOverlay = appState.overlays.first { $0.placement == .pictureInPicture && $0.isActive }
        let pipInput = pipOverlay.flatMap { overlay in appState.inputs.first { $0.id == overlay.assignedInputId } }
        let showsLowerThird = appState.isLowerThirdOnAir && program?.type != .presentation
        
        var state = CompositorState()
        state.program = program.flatMap(source(for:))
        state.preview = preview.flatMap(source(for:))
        state.pip = pipInput.flatMap(source(for:))
        state.tBar = appState.tBarPosition
        state.transition = appState.transition.type
        state.isFTB = appState.isFTB
        state.lowerThird = showsLowerThird ? lowerThirdImage() : nil
        state.graphics = appState.graphics.contains(where: \.isOnAir) ? graphicsImage() : nil
        state.captions = VerseFinder.shared.captionsOnAir && !VerseFinder.shared.caption.isEmpty ? captionImage() : nil
        engine.publish(state)
        
        // Drop resources for inputs that were removed.
        let ids = Set(appState.inputs.map(\.id))
        for id in snapshotSources.keys where !ids.contains(id) {
            snapshotSources[id] = nil; snapshotRenderers[id] = nil
        }
        videoProviders = videoProviders.filter { ids.contains($0.key) }
        stillProviders = stillProviders.filter { ids.contains($0.key) }
    }
    
    private func source(for input: VideoInput) -> CompositorSource? {
        var adjusted: CompositorSource?
        switch input.type {
        case .camera, .screen, .ndi, .webUrl:
            adjusted = LiveSourceHub.shared.source(for: input).map { CompositorSource(provider: $0) }
        case .videoFile:
            // A reloaded video has a new output.
            if let output = VideoPlayerEngine.shared.videoOutput(for: input.id, url: input.fileURL),
               videoProviders[input.id]?.output !== output {
                videoProviders[input.id] = VideoOutputProvider(output: output)
            }
            adjusted = videoProviders[input.id].map { CompositorSource(provider: $0) }
        case .image:
            if stillProviders[input.id] == nil, let url = input.fileURL,
               let cg = MediaImageCache.image(at: url)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                let source = FrameSource()
                source.update(cg)
                stillProviders[input.id] = source
            }
            adjusted = stillProviders[input.id].map { CompositorSource(provider: $0) }
        default:
            // Slides, motion backgrounds, countdowns, bars: drawn by SwiftUI, already adjusted.
            return .prerendered(renderSnapshot(of: input))
        }
        guard var source = adjusted else { return nil }
        source.fill = input.aspectRatioMode == .fill
        source.zoom = input.zoom
        source.panX = input.panX
        source.panY = input.panY
        source.brightness = input.brightness
        source.contrast = input.contrast
        source.saturation = input.saturation
        return source
    }
    
    /// Renders a SwiftUI-drawn input at output size. Called once per tick only for inputs on air.
    private func renderSnapshot(of input: VideoInput) -> FrameSource {
        let source = snapshotSources[input.id] ?? FrameSource()
        snapshotSources[input.id] = source
        let view = AnyView(
            InputRendererView(input: input, appState: appState, isProgramBus: true)
                .frame(width: size.width, height: size.height)
                .environment(\.isOffscreenRender, true)
                .preferredColorScheme(.dark)
        )
        let renderer: ImageRenderer<AnyView>
        if let existing = snapshotRenderers[input.id] {
            renderer = existing
            renderer.content = view // fresh content each tick so animations advance
        } else {
            renderer = ImageRenderer(content: view)
            renderer.scale = 1
            snapshotRenderers[input.id] = renderer
        }
        if let cg = renderer.cgImage { source.update(cg) }
        return source
    }
    
    private var cachedGraphics: CIImage?
    private var graphicsDirty = true
    private var graphicsRenderer: ImageRenderer<AnyView>?
    
    /// Renders on-air graphics only when they change.
    private func graphicsImage() -> CIImage? {
        guard graphicsDirty || cachedGraphics == nil else { return cachedGraphics }
        graphicsDirty = false
        let view = AnyView(GraphicsLayer(graphics: appState.graphics).frame(width: size.width, height: size.height))
        if graphicsRenderer == nil {
            graphicsRenderer = ImageRenderer(content: view)
            graphicsRenderer?.scale = 1
            graphicsRenderer?.isOpaque = false
        } else {
            graphicsRenderer?.content = view
        }
        cachedGraphics = graphicsRenderer?.cgImage.map { CIImage(cgImage: $0) }
        return cachedGraphics
    }
    
    private var cachedLowerThird: CIImage?
    
    private var captionRenderer: ImageRenderer<AnyView>?
    private var cachedCaption: (text: String, top: Bool, image: CIImage?)?

    /// Redrawn only when the words change.
    private func captionImage() -> CIImage? {
        let finder = VerseFinder.shared, top = appState.isLowerThirdOnAir
        if let cached = cachedCaption, cached.text == finder.caption, cached.top == top { return cached.image }
        let view = AnyView(CaptionLayer(finder: finder, avoidsLowerThird: top).frame(width: size.width, height: size.height))
        if captionRenderer == nil {
            captionRenderer = ImageRenderer(content: view)
            captionRenderer?.scale = 1
            captionRenderer?.isOpaque = false
        } else {
            captionRenderer?.content = view
        }
        let image = captionRenderer?.cgImage.map { CIImage(cgImage: $0) }
        cachedCaption = (finder.caption, top, image)
        return image
    }

    private func lowerThirdImage() -> CIImage? {
        guard lowerThirdDirty || cachedLowerThird == nil else { return cachedLowerThird }
        lowerThirdDirty = false
        let view = AnyView(
            BroadcastLowerThirdView(fusion: appState.fusion)
                .frame(width: size.width, height: size.height)
                .environment(\.isOffscreenRender, true)
        )
        if lowerThirdRenderer == nil {
            lowerThirdRenderer = ImageRenderer(content: view)
            lowerThirdRenderer?.scale = 1
            lowerThirdRenderer?.isOpaque = false
        } else {
            lowerThirdRenderer?.content = view
        }
        cachedLowerThird = lowerThirdRenderer?.cgImage.map { CIImage(cgImage: $0) }
        return cachedLowerThird
    }
}

/// The background half of the compositor: owns the Core Image context and the frame clock.
final class CompositorEngine: @unchecked Sendable {
    var onFrame: (@Sendable (MediaSample) -> Void)?
    
    private let size: CGSize
    private let fps: Int
    private let queue = DispatchQueue(label: "aethercast.compositor", qos: .userInteractive)
    private let context = CIContext(options: [.cacheIntermediates: false, .name: "AetherCast Program"])
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
    private var timer: DispatchSourceTimer?
    private var pool: CVPixelBufferPool?
    private var formatDescription: CMVideoFormatDescription?
    private let lock = NSLock()
    private var state = CompositorState()
    
    init(size: CGSize, fps: Int) {
        self.size = size
        self.fps = fps
        CVPixelBufferPoolCreate(nil, nil, [
            kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey: Int(size.width),
            kCVPixelBufferHeightKey: Int(size.height),
            kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary
        ] as CFDictionary, &pool)
    }
    
    func publish(_ newState: CompositorState) {
        lock.lock(); state = newState; lock.unlock()
    }
    
    func start() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1.0 / Double(fps), leeway: .milliseconds(1))
        timer.setEventHandler { [weak self] in self?.renderFrame() }
        timer.resume()
        self.timer = timer
    }
    
    func stop() {
        timer?.cancel()
        timer = nil
    }
    
    private var bounds: CGRect { CGRect(origin: .zero, size: size) }
    
    private func renderFrame() {
        lock.lock(); let state = self.state; lock.unlock()
        output(compose(state))
    }
    
    /// Builds one Program frame from `state`.
    func compose(_ state: CompositorState) -> CIImage {
        let black = CIImage(color: .black).cropped(to: bounds)
        let a = state.program.map(place) ?? black
        var frame = state.preview.map { transition(from: a, to: place($0), progress: state.tBar, type: state.transition) } ?? a
        
        if let pip = state.pip {
            let w = size.width * 0.26, h = size.height * 0.26, margin = size.width * 0.018
            let rect = CGRect(x: size.width - w - margin, y: size.height - h - margin, width: w, height: h)
            let small = place(pip).transformed(by: CGAffineTransform(scaleX: w / size.width, y: h / size.height))
                .transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))
            frame = small.cropped(to: rect).composited(over: frame)
        }
        if let lowerThird = state.lowerThird {
            frame = lowerThird.composited(over: frame)
        }
        if let graphics = state.graphics {
            frame = graphics.composited(over: frame)
        }
        if let captions = state.captions {
            frame = captions.composited(over: frame)
        }
        if state.isFTB {
            frame = black
        }
        return frame.cropped(to: bounds)
    }
    
    /// Renders an image to RGBA bytes (used by tests to check pixels).
    func pixel(of image: CIImage, x: Int, y: Int) -> [UInt8] {
        var data = [UInt8](repeating: 0, count: 4)
        context.render(image, toBitmap: &data, rowBytes: 4, bounds: CGRect(x: x, y: y, width: 1, height: 1),
                       format: .RGBA8, colorSpace: colorSpace)
        return data
    }
    
    /// Fits or fills a source into the output frame and applies zoom, pan and colour.
    private func place(_ source: CompositorSource) -> CIImage {
        guard var image = source.provider.currentImage() else {
            return CIImage(color: .black).cropped(to: bounds)
        }
        let extent = image.extent
        guard extent.width > 0, extent.height > 0 else { return CIImage(color: .black).cropped(to: bounds) }
        let sx = size.width / extent.width, sy = size.height / extent.height
        let scale = (source.fill ? max(sx, sy) : min(sx, sy)) * source.zoom
        image = image.transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let panScale = size.width / 640
        let dx = (size.width - extent.width * scale) / 2 + source.panX * panScale
        let dy = (size.height - extent.height * scale) / 2 - source.panY * panScale // CI's y axis points up
        image = image.transformed(by: CGAffineTransform(translationX: dx, y: dy))
        
        if source.brightness != 0 || source.contrast != 1 || source.saturation != 1 {
            let controls = CIFilter.colorControls()
            controls.inputImage = image
            controls.brightness = Float(source.brightness)
            controls.contrast = Float(source.contrast)
            controls.saturation = Float(source.saturation)
            image = controls.outputImage ?? image
        }
        return image.cropped(to: bounds).composited(over: CIImage(color: .black).cropped(to: bounds))
    }
    
    private func transition(from a: CIImage, to b: CIImage, progress p: Double, type: TransitionType) -> CIImage {
        let p = max(0, min(1, p))
        func faded(_ image: CIImage, _ alpha: Double) -> CIImage {
            image.applyingFilter("CIColorMatrix", parameters: ["inputAVector": CIVector(x: 0, y: 0, z: 0, w: alpha)])
        }
        switch type {
        case .cut:
            return p >= 0.5 ? b : a
        case .fade:
            return faded(b, p).composited(over: a)
        case .wipeLeft:
            let w = size.width * p
            return b.cropped(to: CGRect(x: size.width - w, y: 0, width: w, height: size.height)).composited(over: a)
        case .wipeRight:
            return b.cropped(to: CGRect(x: 0, y: 0, width: size.width * p, height: size.height)).composited(over: a)
        case .slideLeft:
            let outgoing = a.transformed(by: CGAffineTransform(translationX: -size.width * p, y: 0))
            let incoming = b.transformed(by: CGAffineTransform(translationX: size.width * (1 - p), y: 0))
            return incoming.composited(over: outgoing).cropped(to: bounds)
        case .zoom:
            let s = 0.3 + 0.7 * p
            let incoming = b.transformed(by: CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
                .concatenating(CGAffineTransform(scaleX: s, y: s))
                .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
            return faded(incoming, p).composited(over: a).cropped(to: bounds)
        case .stinger:
            if let clip = StingerClip.shared.composite(outgoing: a, incoming: b, progress: p, size: size) {
                return clip.cropped(to: bounds)
            }
            let w = size.width * p
            let wiped = b.cropped(to: CGRect(x: 0, y: 0, width: w, height: size.height)).composited(over: a)
            let bar = CIImage(color: .white).cropped(to: CGRect(x: w - size.width * 0.004, y: 0, width: size.width * 0.008, height: size.height))
            return bar.composited(over: wiped)
        }
    }
    
    private func output(_ image: CIImage) {
        guard let pool else { return }
        var pixelBuffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess, let pixelBuffer else { return }
        context.render(image, to: pixelBuffer, bounds: bounds, colorSpace: colorSpace)
        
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
            allocator: nil, imageBuffer: pixelBuffer, formatDescription: formatDescription,
            sampleTiming: &timing, sampleBufferOut: &sampleBuffer
        )
        if let sampleBuffer { onFrame?(MediaSample(buffer: sampleBuffer)) }
    }
}
