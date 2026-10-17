import Foundation
import AVFoundation
import AppKit
import SwiftUI

public struct DiscoveredCamera: Identifiable, Sendable {
    public let id: String
    public let localizedName: String
    public let isConnected: Bool
    public let isDefault: Bool
}

public final class CameraSessionBox: @unchecked Sendable {
    public let session = AVCaptureSession()
    
    public func start() {
        session.startRunning()
    }
    
    public func stop() {
        session.stopRunning()
    }
}

final class CameraFrameGrabber: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let ciContext = CIContext(options: [CIContextOption.useSoftwareRenderer: false])
    weak var manager: CaptureManager?
    private var isBusy = false
    private var lastFrameTime: CFAbsoluteTime = 0
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !isBusy, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        
        // Throttle frame processing to max 30fps (0.033s) to prevent CPU saturation
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFrameTime >= 0.033 else { return }
        lastFrameTime = now
        
        isBusy = true
        
        let ciImage = CIImage(cvPixelBuffer: pixelBuffer)
        if let cgImage = ciContext.createCGImage(ciImage, from: ciImage.extent) {
            Task { @MainActor [weak self] in
                self?.manager?.updateFrame(cgImage)
                self?.isBusy = false
            }
        } else {
            isBusy = false
        }
    }
}

@MainActor
public final class CaptureManager: ObservableObject {
    public static let shared = CaptureManager()
    
    @Published public private(set) var availableCameras: [DiscoveredCamera] = []
    @Published public var isCameraRunning: Bool = false
    @Published public var activeCameraName: String = "FaceTime HD Camera"
    @Published public var activeCameraId: String = ""
    @Published public var latestCameraFrame: CGImage? = nil
    
    public let sessionBox = CameraSessionBox()
    public var captureSession: AVCaptureSession { sessionBox.session }
    
    private let grabber = CameraFrameGrabber()
    private let videoDataOutput = AVCaptureVideoDataOutput()
    private let videoQueue = DispatchQueue(label: "com.aethercast.videoDataOutput", qos: .userInteractive)
    private var isConfigured = false
    
    public init() {
        grabber.manager = self
        refreshDevices()
        requestAndStartCamera()
    }
    
    public func updateFrame(_ frame: CGImage) {
        self.latestCameraFrame = frame
    }
    
    public func refreshDevices() {
        let discoverySession = AVCaptureDevice.DiscoverySession(
            deviceTypes: [
                .builtInWideAngleCamera,
                .external
            ],
            mediaType: .video,
            position: .unspecified
        )
        
        let defaultDevice = AVCaptureDevice.default(for: .video)
        
        self.availableCameras = discoverySession.devices.map { device in
            DiscoveredCamera(
                id: device.uniqueID,
                localizedName: device.localizedName,
                isConnected: device.isConnected,
                isDefault: device.uniqueID == defaultDevice?.uniqueID
            )
        }
    }
    
    public func requestAndStartCamera() {
        guard !isConfigured else { return }
        
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor in
                if granted {
                    self.startCameraSession()
                }
            }
        }
    }
    
    public func selectCamera(id: String) {
        let session = sessionBox.session
        session.beginConfiguration()
        
        for input in session.inputs {
            session.removeInput(input)
        }
        
        if let device = AVCaptureDevice(uniqueID: id),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
            self.activeCameraName = device.localizedName
            self.activeCameraId = id
        }
        
        session.commitConfiguration()
    }
    
    private func startCameraSession() {
        guard !isConfigured else { return }
        
        let session = sessionBox.session
        session.beginConfiguration()
        session.sessionPreset = .high
        
        if let device = AVCaptureDevice.default(for: .video),
           let input = try? AVCaptureDeviceInput(device: device),
           session.canAddInput(input) {
            session.addInput(input)
            self.activeCameraName = device.localizedName
            self.activeCameraId = device.uniqueID
        }
        
        videoDataOutput.videoSettings = [
            kCVPixelBufferPixelFormatTypeKey as String: Int(kCVPixelFormatType_32BGRA)
        ]
        videoDataOutput.alwaysDiscardsLateVideoFrames = true
        videoDataOutput.setSampleBufferDelegate(grabber, queue: videoQueue)
        
        if session.canAddOutput(videoDataOutput) {
            session.addOutput(videoDataOutput)
        }
        
        session.commitConfiguration()
        isConfigured = true
        
        let box = self.sessionBox
        Task.detached {
            box.start()
            let running = box.session.isRunning
            await MainActor.run {
                CaptureManager.shared.isCameraRunning = running
            }
        }
    }
}

public struct CameraLiveFeedRepresentable: NSViewRepresentable {
    public let session: AVCaptureSession
    
    public func makeNSView(context: Context) -> CameraPreviewNSView {
        CameraPreviewNSView(session: session)
    }
    
    public func updateNSView(_ nsView: CameraPreviewNSView, context: Context) {
        nsView.previewLayer?.session = session
    }
}

public class CameraPreviewNSView: NSView {
    public var previewLayer: AVCaptureVideoPreviewLayer?
    
    public init(session: AVCaptureSession) {
        super.init(frame: .zero)
        wantsLayer = true
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        self.layer = layer
        self.previewLayer = layer
    }
    
    required init?(coder: NSCoder) { fatalError() }
    
    public override func layout() {
        super.layout()
        previewLayer?.frame = bounds
    }
}
