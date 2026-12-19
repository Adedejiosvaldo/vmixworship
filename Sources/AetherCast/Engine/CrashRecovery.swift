import Foundation
import AppKit

/// What was live, kept on disk while it's live so it can be put back after a crash or power cut.
struct LiveSession: Codable, Equatable {
    var savedAt = Date()
    /// The whole item, because scripture sent straight from the Bible isn't in the service order.
    var item: ScheduleItem?
    var slideIndex = 0
    /// Countdown slides keep counting from here.
    var slideStartedAt: Date?
    var loopSeconds: Int?
    var isTextCleared = false
    var isBlackout = false
    var isLogoOn = false
    var projectionMode: String?

    var programInputID: UUID?
    var previewInputID: UUID?
    var programName: String?
    var isFadedToBlack = false
    var overlayIDs: [Int] = []
    var graphicIDs: [UUID] = []

    /// The running sermon timer (its length and title), and when it would have started from zero.
    var timer: StageCountdownTimer?
    var timerStartedAt: Date?
    var projectorScreen: String?
    var stageScreen: String?
    var wasStreaming = false
    var wasRecording = false

    /// An open setup with nothing on air comes back by itself, so there's nothing to ask about.
    var isWorthRestoring: Bool {
        item != nil || projectorScreen != nil || stageScreen != nil || wasStreaming || wasRecording || timerStartedAt != nil
    }

    /// The same show, ignoring when it was noted and the small drift in the timer's start.
    func isSameShow(as other: LiveSession) -> Bool {
        var a = self, b = other
        a.savedAt = b.savedAt
        if let x = a.timerStartedAt, let y = b.timerStartedAt, abs(x.timeIntervalSince(y)) < 3 { a.timerStartedAt = b.timerStartedAt }
        return a == b
    }

    /// One line for each thing that would come back.
    var summary: [String] {
        var lines: [String] = []
        if let item { lines.append("Slide \(slideIndex + 1) of “\(item.title)”") }
        if let programName { lines.append("“\(programName)” on Program") }
        if let projectorScreen { lines.append("Projector on \(projectorScreen)") }
        if let stageScreen { lines.append("Stage display on \(stageScreen)") }
        if timerStartedAt != nil { lines.append("The sermon timer, with the lost time counted") }
        if wasStreaming { lines.append("The live stream") }
        if wasRecording { lines.append("Recording, in a new file. The earlier file is kept.") }
        return lines
    }
}

/// Notes what's live every second, clears the note on a normal quit, and offers to put it
/// back when the last run ended without one. Nothing goes on air until the operator says so.
@MainActor
final class CrashRecovery {
    static let shared = CrashRecovery()
    /// Older than this it's another service, not this one.
    static let maxAge: TimeInterval = 4 * 3600

    private let url: URL
    private var lastSaved: LiveSession?
    private var timer: Timer?

    init(url: URL = AppStorageLocation.directory.appendingPathComponent("live-session.json")) { self.url = url }

    /// What was live when the last run ended badly, if it's recent enough to matter.
    func interrupted(now: Date = Date()) -> LiveSession? {
        guard let data = try? Data(contentsOf: url),
              let session = try? JSONDecoder().decode(LiveSession.self, from: data),
              session.isWorthRestoring, (-60...Self.maxAge).contains(now.timeIntervalSince(session.savedAt)) else { return nil }
        return session
    }

    /// At launch: ask if needed, then start noting what's live.
    func start(_ app: AppState) {
        // The note stays on disk until the answer, so a second crash here loses nothing.
        if let session = interrupted(), ask(session) { app.restore(session) }
        note(app.liveSession())
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self, weak app] _ in
            MainActor.assumeIsolated { if let app { self?.note(app.liveSession()) } }
        }
        RunLoop.main.add(timer, forMode: .common) // also while a menu or slider is held
        self.timer = timer
    }

    /// Saves the note when the show changed, and refreshes its time every minute.
    func note(_ session: LiveSession) {
        guard session.isWorthRestoring else {
            if lastSaved != nil || FileManager.default.fileExists(atPath: url.path) { clear() }
            return
        }
        if let lastSaved, lastSaved.isSameShow(as: session), session.savedAt.timeIntervalSince(lastSaved.savedAt) < 60 { return }
        guard let data = try? JSONEncoder().encode(session), (try? data.write(to: url, options: .atomic)) != nil else { return }
        lastSaved = session
    }

    /// A normal quit: there's nothing to recover.
    func finish() {
        timer?.invalidate()
        timer = nil
        clear()
    }

    private func clear() {
        try? FileManager.default.removeItem(at: url)
        lastSaved = nil
    }

    private func ask(_ session: LiveSession) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Put back what was live?"
        alert.informativeText = "AetherCast closed unexpectedly. This was live:\n\n"
            + session.summary.map { "•  \($0)" }.joined(separator: "\n")
        alert.addButton(withTitle: "Put It Back")
        alert.addButton(withTitle: "Start With Nothing Live")
        return alert.runModal() == .alertFirstButtonReturn
    }
}

extension AppState {
    func liveSession(now: Date = Date()) -> LiveSession {
        var s = LiveSession(savedAt: now)
        // While following another desk the slide is theirs, and comes back with the connection.
        if fusion.slideForwarder == nil, let item = fusion.activeItem, fusion.activeSlide != nil {
            s.item = item
            s.slideIndex = item.activeSlideIndex
            s.slideStartedAt = fusion.activeSlideStartedAt
            s.loopSeconds = fusion.loopSeconds
        }
        s.isTextCleared = fusion.isTextCleared
        s.isBlackout = fusion.isBlackout
        s.isLogoOn = fusion.isLogoActive
        s.projectionMode = fusion.projectionMode.rawValue
        s.programInputID = programInput?.id
        s.previewInputID = previewInput?.id
        s.programName = programInput?.name
        s.isFadedToBlack = isFTB
        s.overlayIDs = overlays.filter(\.isActive).map(\.id)
        // Name straps that switch themselves off have had their moment.
        s.graphicIDs = graphics.filter { $0.isOnAir && $0.autoOffSeconds == nil }.map(\.id)
        if stageTimer.isRunning {
            s.timerStartedAt = now.addingTimeInterval(-Double(stageTimer.elapsedSeconds))
            s.timer = stageTimer
            s.timer?.elapsedSeconds = 0 // counted from timerStartedAt
        }
        let routing = OutputRoutingManager.shared
        s.projectorScreen = routing.fohOutput.screenName
        s.stageScreen = routing.stageOutput.screenName
        s.wasStreaming = broadcast.isStreamOn
        s.wasRecording = broadcast.isRecording
        return s
    }

    /// Puts a session back on air. Anything that can't come back is named in a notice.
    func restore(_ session: LiveSession, now: Date = Date()) {
        var missing: [String] = []
        // The switcher first, so the projector and stream open on the right picture.
        if let id = session.programInputID, let index = inputs.firstIndex(where: { $0.id == id }) {
            programInputIndex = index + 1
        } else if let name = session.programName {
            missing.append("“\(name)”")
        }
        if let id = session.previewInputID, let index = inputs.firstIndex(where: { $0.id == id }) { previewInputIndex = index + 1 }
        isFTB = session.isFadedToBlack
        for i in overlays.indices { overlays[i].isActive = session.overlayIDs.contains(overlays[i].id) }
        for i in graphics.indices where session.graphicIDs.contains(graphics[i].id) { graphics[i].isOnAir = true }

        if let mode = session.projectionMode.flatMap(PresentationProjectionMode.init(rawValue:)) { fusion.projectionMode = mode }
        if let item = session.item {
            fusion.restoreLive(item: item, slideIndex: session.slideIndex, startedAt: session.slideStartedAt, loopSeconds: session.loopSeconds)
        }
        fusion.isTextCleared = session.isTextCleared
        fusion.isBlackout = session.isBlackout
        fusion.isLogoActive = session.isLogoOn
        if let started = session.timerStartedAt {
            if let timer = session.timer { stageTimer = timer }
            stageTimer.elapsedSeconds = max(0, Int(now.timeIntervalSince(started)))
            stageTimer.isRunning = true
        }

        missing += OutputRoutingManager.shared.reopen(projector: session.projectorScreen, stage: session.stageScreen, appState: self)
        if session.wasRecording, !broadcast.isRecording {
            if broadcast.recordingFolder != nil { broadcast.toggleRecording() } else { missing.append("recording") }
        }
        if session.wasStreaming, !broadcast.isStreamOn { broadcast.toggleStreaming() }
        showNotice(OperatorNotice(message: missing.isEmpty
            ? "What was live is back."
            : "Back, except \(missing.joined(separator: " and ")). Check the connection, then turn it on again."))
    }
}
