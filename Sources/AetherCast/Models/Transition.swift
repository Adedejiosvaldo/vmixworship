import Foundation
import SwiftUI

public enum TransitionType: String, CaseIterable, Identifiable, Codable, Sendable {
    case cut = "Cut"
    case fade = "Fade (Dissolve)"
    case wipeLeft = "Wipe Left"
    case wipeRight = "Wipe Right"
    case slideLeft = "Slide"
    case zoom = "Zoom"
    case stinger = "Stinger"
    
    public var id: String { rawValue }
    
    public var shortName: String {
        switch self {
        case .cut: return "CUT"
        case .fade: return "FADE"
        case .wipeLeft: return "WIPE ◀"
        case .wipeRight: return "WIPE ▶"
        case .slideLeft: return "SLIDE"
        case .zoom: return "ZOOM"
        case .stinger: return "STINGER"
        }
    }
    
    public var iconName: String {
        switch self {
        case .cut: return "scissors"
        case .fade: return "square.2.layers.3d.top.filled"
        case .wipeLeft: return "arrow.left.square.fill"
        case .wipeRight: return "arrow.right.square.fill"
        case .slideLeft: return "arrow.right.to.line"
        case .zoom: return "plus.magnifyingglass"
        case .stinger: return "bolt.shield.fill"
        }
    }
}

public struct TransitionConfig: Sendable, Hashable, Codable {
    public var type: TransitionType
    public var durationMs: Double // e.g. 500ms
    public var progress: Double // 0.0 to 1.0 (controlled by T-Bar or Auto timer)
    public var isAutoRunning: Bool
    
    public init(
        type: TransitionType = .fade,
        durationMs: Double = 500.0,
        progress: Double = 0.0,
        isAutoRunning: Bool = false
    ) {
        self.type = type
        self.durationMs = durationMs
        self.progress = progress
        self.isAutoRunning = isAutoRunning
    }
}

/// One of the Switcher's one-click transition buttons, with its own length.
public struct TransitionPreset: Codable, Hashable, Sendable {
    public var type: TransitionType
    public var durationMs: Double

    public init(_ type: TransitionType, _ durationMs: Double = 500) {
        self.type = type
        self.durationMs = durationMs
    }

    public static let defaults = [TransitionPreset(.fade), TransitionPreset(.wipeLeft), TransitionPreset(.slideLeft)]
}
