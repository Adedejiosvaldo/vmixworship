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

@MainActor
public final class CaptureManager: ObservableObject {
    public static let shared = CaptureManager()
    
    @Published public private(set) var availableCameras: [DiscoveredCamera] = []
    @Published public var isCameraRunning: Bool = false
    @Published public var activeCameraName: String = "FaceTime HD Camera"
    
    public let sessionBox = CameraSessionBox()
    public var captureSession: AVCaptureSession { sessionBox.session }
    
    private var isConfigured = false
    
    public init() {
        refreshDevices()
        requestAndStartCamera()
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
            isConfigured = true
        }
        
        session.commitConfiguration()
        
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
