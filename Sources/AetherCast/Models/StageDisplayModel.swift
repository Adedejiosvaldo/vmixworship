import Foundation

public struct StageCountdownTimer: Codable, Sendable, Hashable {
    public var title: String
    public var targetSeconds: Int // e.g. 300 for 5 minutes
    public var elapsedSeconds: Int
    public var isRunning: Bool
    public var isCountDown: Bool // true for countdown, false for countup
    public var warningThresholdSeconds: Int // e.g. 60s -> turns yellow/red
    
    public init(
        title: String = "Sermon Timer",
        targetSeconds: Int = 1800,
        elapsedSeconds: Int = 0,
        isRunning: Bool = false,
        isCountDown: Bool = true,
        warningThresholdSeconds: Int = 120
    ) {
        self.title = title
        self.targetSeconds = targetSeconds
        self.elapsedSeconds = elapsedSeconds
        self.isRunning = isRunning
        self.isCountDown = isCountDown
        self.warningThresholdSeconds = warningThresholdSeconds
    }
    
    public var remainingSeconds: Int {
        if isCountDown {
            return targetSeconds - elapsedSeconds
        } else {
            return elapsedSeconds
        }
    }
    
    public var isOvertime: Bool {
        isCountDown && remainingSeconds < 0
    }
    
    public var formattedTime: String {
        let secs = abs(remainingSeconds)
        let hours = secs / 3600
        let minutes = (secs % 3600) / 60
        let seconds = secs % 60
        
        let prefix = isOvertime ? "-" : ""
        if hours > 0 {
            return String(format: "%@%d:%02d:%02d", prefix, hours, minutes, seconds)
        } else {
            return String(format: "%@%02d:%02d", prefix, minutes, seconds)
        }
    }
}

public struct StageAlert: Sendable, Hashable {
    public var message: String
    public var isActive: Bool
    public var isUrgent: Bool // Nursery alerts vs standard stage note
    public var timestamp: Date
    
    public init(message: String = "", isActive: Bool = false, isUrgent: Bool = false, timestamp: Date = Date()) {
        self.message = message
        self.isActive = isActive
        self.isUrgent = isUrgent
        self.timestamp = timestamp
    }
}
