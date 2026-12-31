import Foundation
import AppKit
import SwiftUI
import CoreImage
import CoreVideo
import QuartzCore

/// Latest frame of a live source (camera, screen, video file, or a rendered SwiftUI view).
/// Written from capture threads, read by the compositor thread and on-screen layers.
public final class FrameSource: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: CVPixelBuffer?
    private var image: CIImage?
    private var frameNumber: UInt64 = 0
    private var updatedAt: TimeInterval?
    
    public init() {}
    
    /// Stores a GPU-backed frame (camera, screen, video).
    public func update(_ pixelBuffer: CVPixelBuffer) {
        lock.lock()
        buffer = pixelBuffer
        image = nil
        frameNumber &+= 1
        updatedAt = CACurrentMediaTime()
        lock.unlock()
    }
    
    /// Stores a rendered image (SwiftUI snapshot, still image).
    public func update(_ cgImage: CGImage) {
        lock.lock()
        buffer = nil
        image = CIImage(cgImage: cgImage)
        frameNumber &+= 1
        updatedAt = CACurrentMediaTime()
        lock.unlock()
    }
    
    /// When the last frame came in (`CACurrentMediaTime`), or nil if none has.
    var lastFrameAt: TimeInterval? { lock.lock(); defer { lock.unlock() }; return updatedAt }

    public func currentImage() -> CIImage? {
        lock.lock(); defer { lock.unlock() }
        if let buffer { return CIImage(cvPixelBuffer: buffer) }
        return image
    }
    
    /// What an on-screen layer can show directly, plus a counter to skip unchanged frames.
    func layerContents() -> (Any?, UInt64) {
        lock.lock(); defer { lock.unlock() }
        if let buffer, let surface = CVPixelBufferGetIOSurface(buffer)?.takeUnretainedValue() {
            return (surface, frameNumber)
        }
        if let image, let cg = image.cgImage { return (cg, frameNumber) }
        return (nil, frameNumber)
    }
}

/// Shows a `FrameSource` in a CALayer, refreshed at display rate without re-running SwiftUI.
struct FrameSourceView: NSViewRepresentable {
    let source: FrameSource
    var fill: Bool = false
    
    func makeNSView(context: Context) -> FrameSourceNSView {
        FrameSourceNSView(source: source, fill: fill)
    }
    
    func updateNSView(_ view: FrameSourceNSView, context: Context) {
        view.source = source
        view.layer?.contentsGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}

final class FrameSourceNSView: NSView {
    var source: FrameSource
    private var lastFrame: UInt64 = .max
    private var timer: Timer?
    
    init(source: FrameSource, fill: Bool) {
        self.source = source
        super.init(frame: .zero)
        wantsLayer = true
        layer?.backgroundColor = NSColor.black.cgColor
        layer?.contentsGravity = fill ? .resizeAspectFill : .resizeAspect
        layer?.masksToBounds = true
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        guard window != nil else { return }
        // 30 fps is plenty for monitors; output recording runs on its own clock.
        let timer = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    
    private func refresh() {
        let (contents, frame) = source.layerContents()
        guard frame != lastFrame else { return }
        lastFrame = frame
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer?.contents = contents
        CATransaction.commit()
    }
}
