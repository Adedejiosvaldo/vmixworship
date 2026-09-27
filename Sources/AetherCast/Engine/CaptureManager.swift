import Foundation
import AVFoundation

public struct DiscoveredCamera: Identifiable, Sendable {
    public let id: String
    public let localizedName: String
    public let isConnected: Bool
    public let isDefault: Bool
}

@MainActor
public final class CaptureManager: ObservableObject {
    public static let shared = CaptureManager()
    
    @Published public private(set) var availableCameras: [DiscoveredCamera] = []
    
    public init() {
        refreshDevices()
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
}
