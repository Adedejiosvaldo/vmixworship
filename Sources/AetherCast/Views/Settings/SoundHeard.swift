import Foundation

/// Service Check's Sound row goes green only after it has really heard something.
/// Matches windows/src/js/sound-check.js.
struct SoundHeard: Equatable {
    /// Louder than a quiet room's hiss, in dBFS.
    static let threshold: Float = -45
    /// Pauses in speech don't turn it off again.
    static let hold: TimeInterval = 10

    private(set) var isHeard = false
    private var last = Date.distantPast

    mutating func update(_ peak: Float, now: Date = Date()) {
        if MeterScale.decibels(peak) >= Self.threshold { last = now }
        isHeard = now.timeIntervalSince(last) <= Self.hold
    }
}
