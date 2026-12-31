import Foundation
import HaishinKit

/// How well one destination is keeping up, from what is really being sent.
public enum StreamHealth: String, Sendable {
    case good, weak, struggling

    public var title: String {
        switch self {
        case .good: return "Good"
        case .weak: return "Weak"
        case .struggling: return "Struggling"
        }
    }
}

/// Decides the video bitrate once a second: down quickly when sending falls behind, up slowly
/// once it has kept up for a while. The same rules as Windows (quality.rs); both apps are
/// checked against Support/stream-quality-cases.json.
struct QualityRules: Sendable {
    static let floorKbps = 600
    static let audioKbps = 160
    /// Seconds a change is given to work before the next one down.
    static let settle = 6
    /// Seconds of keeping up before trying higher. Doubles each time that turns out too high.
    static let firstWait = 20
    static let longestWait = 240
    /// Seconds behind after which starting again is better than catching up.
    static let tooFarBehind = 15.0

    let max: Int
    let floor: Int
    let automatic: Bool
    private(set) var kbps: Int
    private(set) var health = StreamHealth.good

    private var sent: [Double] = []
    private var lastBehind = 0.0
    private var trouble = 0, calm = 0, sinceChange = 0, sinceRaise = 1000
    private var wait = QualityRules.firstWait

    init(max: Int, automatic: Bool) {
        self.max = max
        self.automatic = automatic
        floor = Swift.min(max, Self.floorKbps)
        kbps = max
    }

    /// One second's readings. Returns the new bitrate when it should change.
    mutating func tick(sentKbps: Double, behind: Double) -> Int? {
        sent.append(sentKbps)
        if sent.count > 3 { sent.removeFirst() }
        sinceChange += 1
        sinceRaise += 1
        if behind <= 1 { trouble = 0 } else if behind > lastBehind + 0.05 { trouble += 1 }
        calm = behind < 0.5 ? calm + 1 : 0
        lastBehind = behind

        let before = kbps
        if automatic, sinceChange >= Self.settle, trouble >= 2, kbps > floor {
            let through = sent.reduce(0, +) / Double(sent.count)
            wait = sinceRaise <= 30 ? Swift.min(wait * 2, Self.longestWait) : Self.firstWait
            set(Swift.max(Swift.min(Double(kbps) * 0.7, through * 0.85 - Double(Self.audioKbps)), Double(kbps) * 0.3))
        } else if automatic, calm >= wait, kbps < max {
            set(Double(kbps) * 1.25)
            sinceRaise = 0
        }
        health = behind >= 3 ? .struggling : (behind >= 1 || kbps < max) ? .weak : .good
        return kbps == before ? nil : kbps
    }

    /// The connection was lost. If it was too slow, the next one starts lower.
    mutating func dropped(tooSlow: Bool) {
        if tooSlow, automatic { set(Double(kbps) * 0.6) }
        sent = []
        lastBehind = 0
        trouble = 0
        calm = 0
        sinceChange = 0
        health = kbps < max ? .weak : .good
    }

    private mutating func set(_ value: Double) {
        kbps = Swift.min(max, Swift.max(floor, Int(value / 10) * 10))
        trouble = 0
        calm = 0
        sinceChange = 0
    }
}

/// One destination's quality while the stream is on, kept through reconnects.
/// Called from the network's own tasks.
final class StreamQuality: @unchecked Sendable {
    private let lock = NSLock()
    private var rules: QualityRules
    private var made: [Double] = []
    private var lastSent = 0
    private var slow = false
    /// After every reading, on the calling thread.
    var onReading: (@Sendable (_ kbps: Int, _ health: StreamHealth) -> Void)?

    init(maxKbps: Int, automatic: Bool) { rules = QualityRules(max: maxKbps, automatic: automatic) }

    var kbps: Int { lock.withLock { rules.kbps } }
    var maxKbps: Int { rules.max }
    /// So far behind that the connection should be started again.
    var isTooFarBehind: Bool { lock.withLock { slow } }

    /// Once a second: all the bytes sent so far, and those still waiting to go.
    func measure(totalSent: Int, waiting: Int) -> Int? {
        let (change, kbps, health): (Int?, Int, StreamHealth) = lock.withLock {
            let produced = Double(totalSent + waiting)
            made.append(produced)
            if made.count > 90 { made.removeFirst() }
            let behind = Self.behind(made: made, sent: Double(totalSent))
            let change = rules.tick(sentKbps: Double(max(0, totalSent - lastSent)) * 8 / 1000, behind: behind)
            lastSent = totalSent
            slow = behind > QualityRules.tooFarBehind
            return (change, rules.kbps, rules.health)
        }
        onReading?(kbps, health)
        return change
    }

    func dropped() {
        lock.withLock {
            rules.dropped(tooSlow: slow)
            made = []
            lastSent = 0
            slow = false
        }
    }

    /// How long ago the bytes now going out were made. `made` is the running total each second.
    static func behind(made: [Double], sent: Double) -> Double {
        guard let i = made.firstIndex(where: { $0 > sent }) else { return 0 }
        let start = i > 0 ? made[i - 1] : 0
        return Double(made.count - 1 - i) + (made[i] - sent) / Swift.max(1, made[i] - start)
    }
}

/// Connects the rules to HaishinKit's once-a-second network report.
struct QualityStrategy: StreamBitRateStrategy {
    let quality: StreamQuality
    let mamimumVideoBitRate: Int // spelled as the library has it
    let mamimumAudioBitRate = 0

    func adjustBitrate(_ event: NetworkMonitorEvent, stream: some StreamConvertible) async {
        let report: NetworkMonitorReport
        switch event {
        case .status(let r), .publishInsufficientBWOccured(let r): report = r
        case .reset: return
        }
        guard let kbps = quality.measure(totalSent: report.totalBytesOut, waiting: report.currentQueueBytesOut) else { return }
        var settings = await stream.videoSettings
        settings.bitRate = kbps * 1000
        try? await stream.setVideoSettings(settings)
    }
}

// MARK: - Upload speed

/// Measures this connection's upload speed by sending made-up data to Cloudflare's public
/// speed test. Only runs when asked.
enum UploadTest {
    struct TooSlow: LocalizedError { var errorDescription: String? { "The test didn't finish. Check your internet connection." } }

    static func measure() async throws -> Double {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: URL(string: "https://speed.cloudflare.com/__up")!)
        request.httpMethod = "POST"
        request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        // Bigger each time, until one takes long enough to trust.
        var size = 500_000
        while true {
            let start = Date()
            let (_, response) = try await session.upload(for: request, from: Data(count: size))
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw TooSlow() }
            let seconds = Date().timeIntervalSince(start)
            if seconds >= 3 || size >= 32_000_000 { return Double(size) * 8 / 1000 / seconds }
            size *= 2
        }
    }

    /// The bitrate to use for each destination: 60% of the speed, shared out, and no more than
    /// the picture needs. nil when even the lowest setting wouldn't fit.
    static func suggest(uploadKbps: Double, destinations: Int, height: Int) -> Int? {
        let share = uploadKbps * 0.6 / Double(max(1, destinations)) - Double(QualityRules.audioKbps)
        let enough = height <= 720 ? 4500 : height <= 1080 ? 6000 : 20_000
        let kbps = min(enough, Int(share / 500) * 500)
        return kbps >= 1500 ? kbps : nil
    }
}
