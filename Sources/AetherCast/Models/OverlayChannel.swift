import Foundation
import SwiftUI

public enum OverlayPlacement: String, CaseIterable, Identifiable, Codable, Sendable {
    case lowerThird = "Lower Third"
    case lowerThirdSide = "Lower Third (Side Box)"
    case pictureInPicture = "Picture in Picture (PiP)"
    case topBanner = "Top Banner / News Ticker"
    case splitScreen = "Split Screen (50/50)"
    case fullScreen = "Full Screen Alpha Key"
    
    public var id: String { rawValue }
    
    public var iconName: String {
        switch self {
        case .lowerThird: return "rectangle.bottomhalf.filled"
        case .lowerThirdSide: return "rectangle.inset.bottomtrailing.filled"
        case .pictureInPicture: return "pip.exit"
        case .topBanner: return "rectangle.tophalf.filled"
        case .splitScreen: return "rectangle.split.2x1.fill"
        case .fullScreen: return "rectangle.fill"
        }
    }
}

public enum OverlayAnimation: String, CaseIterable, Identifiable, Codable, Sendable {
    case fade = "Smooth Fade"
    case flyFromBottom = "Fly from Bottom"
    case flyFromLeft = "Fly from Left"
    case zoom = "Zoom Pop"
    case cut = "Instant Cut"
    
    public var id: String { rawValue }
}

public struct OverlayChannel: Identifiable, Hashable, Sendable, Codable {
    public let id: Int // 1, 2, 3, 4
    public var name: String { customTitle ?? placement.rawValue }
    public var assignedInputId: UUID?
    public var placement: OverlayPlacement
    public var animation: OverlayAnimation
    public var durationMs: Double
    public var isActive: Bool
    public var opacity: Double
    public var customTitle: String?
    public var customSubtitle: String?
    
    public init(
        id: Int,
        assignedInputId: UUID? = nil,
        placement: OverlayPlacement = .lowerThird,
        animation: OverlayAnimation = .flyFromBottom,
        durationMs: Double = 350.0,
        isActive: Bool = false,
        opacity: Double = 1.0,
        customTitle: String? = nil,
        customSubtitle: String? = nil
    ) {
        self.id = id
        self.assignedInputId = assignedInputId
        self.placement = placement
        self.animation = animation
        self.durationMs = durationMs
        self.isActive = isActive
        self.opacity = opacity
        self.customTitle = customTitle
        self.customSubtitle = customSubtitle
    }
}
