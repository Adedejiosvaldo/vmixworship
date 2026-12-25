import Foundation
import AVFoundation
@preconcurrency import Speech
import Combine

/// Turns a microphone into text with Apple's speech recognition, on this Mac only.
/// Recognition runs in short sessions that are renewed by themselves, so it can listen
/// for a whole service.
final class SpeechListener: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let queue = DispatchQueue(label: "aethercast.speech", qos: .userInitiated)
    private var session: AVCaptureSession?
    private var recognizer: SFSpeechRecognizer?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var taskStarted = Date()
    private var running = false
    /// Text of the current session, as it grows.
    var onText: (@Sendable (String) -> Void)?
    var onProblem: (@Sendable (String) -> Void)?

    /// About a minute per session is what on-device recognition handles best.
    static let sessionLength: TimeInterval = 50

    func start(deviceUID: String?) {
        queue.async { [self] in
            stopLocked()
            let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
            guard let recognizer, recognizer.supportsOnDeviceRecognition else {
                onProblem?("This Mac can't recognise speech on its own. Add English (US) in System Settings → Keyboard → Dictation.")
                return
            }
            self.recognizer = recognizer
            let device = deviceUID.flatMap(AVCaptureDevice.init(uniqueID:)) ?? AVCaptureDevice.default(for: .audio)
            guard let device, let input = try? AVCaptureDeviceInput(device: device) else {
                onProblem?("Couldn't open the microphone. Check it's plugged in and AetherCast is allowed to use it.")
                return
            }
            let capture = AVCaptureSession()
            let output = AVCaptureAudioDataOutput()
            output.setSampleBufferDelegate(self, queue: queue)
            guard capture.canAddInput(input), capture.canAddOutput(output) else {
                onProblem?("That microphone is busy.")
                return
            }
            capture.addInput(input)
            capture.addOutput(output)
            session = capture
            running = true
            beginTask()
            capture.startRunning()
        }
    }

    func stop() { queue.async { [self] in stopLocked() } }

    private func stopLocked() {
        running = false
        session?.stopRunning()
        session = nil
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
    }

    private func beginTask() {
        guard running, let recognizer else { return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.addsPunctuation = false
        // Help recognition with words a sermon uses.
        request.contextualStrings = ["chapter", "verse", "verses", "Corinthians", "Thessalonians", "Philippians",
                                     "Ephesians", "Colossians", "Deuteronomy", "Ecclesiastes", "Habakkuk", "Zephaniah"]
        self.request = request
        taskStarted = Date()
        task = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            if let result { self.onText?(result.bestTranscription.formattedString) }
            if error != nil || result?.isFinal == true {
                // Start the next session; anything said in between is picked up by it.
                self.queue.async {
                    guard self.running, self.request === request else { return }
                    self.task = nil
                    self.beginTask()
                }
            }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard running else { return }
        request?.appendAudioSampleBuffer(sampleBuffer)
        if Date().timeIntervalSince(taskStarted) > Self.sessionLength, let request {
            request.endAudio() // the result handler starts the next session
            taskStarted = .distantFuture
        }
    }
}

/// Listens to the preacher and finds the passages they mention. What happens to one is up to
/// `mode`; `VerseFollower` does it.
@MainActor
public final class VerseFinder: ObservableObject {
    public static let shared = VerseFinder()

    /// What to do with a passage as it's mentioned.
    public enum Mode: String, CaseIterable, Sendable {
        /// Only list it.
        case suggest = "Suggest"
        /// Go to it in the Bible, cued in Preview.
        case preview = "Preview"
        /// The same, and put spoken references on the screen.
        case live = "Live"
    }

    public struct Suggestion: Identifiable, Equatable {
        public let id = UUID()
        public let passage: HeardPassage
        public let heard: String
        public let time: Date
    }

    @Published public internal(set) var isListening = false
    /// Listening for verses, not only for captions.
    @Published public internal(set) var isFollowing = false
    @Published public var mode: Mode = .preview { didSet { UserDefaults.standard.set(mode.rawValue, forKey: "verseFinder.mode") } }
    /// The passage being talked about now.
    @Published public private(set) var latest: HeardPassage?
    private var latestAt = Date.distantPast
    /// "Read that in the ASV": called with the translation's code, once each time it's said.
    var onTranslation: ((String) -> Void)?
    private var translationHeard: String?
    @Published public private(set) var problem: String?
    /// Newest first.
    @Published public private(set) var suggestions: [Suggestion] = []
    /// The last couple of lines said, for captions.
    @Published public private(set) var caption = ""
    /// Captions on the stream and recording.
    @Published public var captionsOnAir = false
    @Published public var microphoneUID: String? { didSet { UserDefaults.standard.set(microphoneUID, forKey: "verseFinder.mic") } }
    @Published public var recognisesQuotes = true { didSet { UserDefaults.standard.set(recognisesQuotes, forKey: "verseFinder.quotes") } }

    /// The same passage isn't suggested twice within this time.
    static let repeatWindow: TimeInterval = 90
    /// Captions clear this long after the last words.
    static let captionHold: TimeInterval = 4
    static let maxSuggestions = 6
    /// "Verse 10" on its own belongs to the last passage for this long.
    static let contextWindow: TimeInterval = 20 * 60

    private let parser: SpokenReferenceParser
    private var quoteIndex: VerseQuoteIndex?
    private let listener = SpeechListener()
    private var lastText = ""
    private var lastSpokeAt = Date.distantPast
    private var captionTask: Task<Void, Never>?
    var now: () -> Date = Date.init
    /// macOS replies on a background thread. The reply has to be `@Sendable`: otherwise Swift
    /// expects it on the main thread and stops the app when it isn't.
    var askPermission: (@escaping @Sendable (SFSpeechRecognizerAuthorizationStatus) -> Void) -> Void = { reply in
        SFSpeechRecognizer.requestAuthorization(reply)
    }

    init(parser: SpokenReferenceParser = .bible, quoteIndex: VerseQuoteIndex? = nil) {
        self.parser = parser
        self.quoteIndex = quoteIndex
        microphoneUID = UserDefaults.standard.string(forKey: "verseFinder.mic")
        recognisesQuotes = UserDefaults.standard.object(forKey: "verseFinder.quotes") as? Bool ?? true
        mode = UserDefaults.standard.string(forKey: "verseFinder.mode").flatMap(Mode.init) ?? .preview
        listener.onText = { [weak self] text in Task { @MainActor in self?.heard(text) } }
        listener.onProblem = { [weak self] problem in Task { @MainActor in self?.problem = problem; self?.isListening = false; self?.isFollowing = false } }
    }

    // MARK: Listening

    public func toggleListening() {
        if isListening, isFollowing { return stopListening() }
        latest = nil
        isFollowing = true
        if !isListening { startListening() } // it may be on already, for captions
    }

    public func startListening() {
        problem = nil
        askPermission { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                guard status == .authorized else {
                    self.isFollowing = false
                    self.problem = "Speech recognition is off for AetherCast. Turn it on in System Settings → Privacy & Security → Speech Recognition."
                    return
                }
                self.loadQuotesIfNeeded()
                self.isListening = true
                self.lastText = ""
                self.listener.start(deviceUID: self.microphoneUID)
            }
        }
    }

    public func stopListening() {
        listener.stop()
        isListening = false
        isFollowing = false
        caption = ""
    }

    private func loadQuotesIfNeeded() {
        guard quoteIndex == nil, recognisesQuotes else { return }
        Task.detached(priority: .utility) {
            let index = VerseQuoteIndex(verses: BibleEngine.shared.allVerses(translation: .kjv))
            await MainActor.run { VerseFinder.shared.quoteIndex = index }
        }
    }

    // MARK: What was heard

    /// The recognised text so far in this session (it grows, and earlier words can change).
    func heard(_ text: String) {
        let words = text.split(separator: " ")
        guard !words.isEmpty else { return }
        lastText = text
        lastSpokeAt = now()

        // Only the latest words: earlier ones were looked at already.
        let recent = words.suffix(24).joined(separator: " ")
        let context = now().timeIntervalSince(latestAt) < Self.contextWindow ? latest : nil
        if let passage = parser.references(in: words.suffix(28).joined(separator: " "), after: context, skipping: words.count > 28 ? 4 : 0).last {
            suggest(passage, heard: recent)
        } else if recognisesQuotes, let passage = quoteIndex?.match(words.suffix(30).joined(separator: " ")) {
            suggest(passage, heard: recent)
        }
        updateCaption(words)

        let code = SpokenReferenceParser.translation(in: words.suffix(12).joined(separator: " "),
                                                     of: BibleTranslation.allCases.map { ($0.code, $0.fullName) })
        if code != translationHeard {
            translationHeard = code
            if let code { onTranslation?(code) }
        }
    }

    /// Going back to an earlier passage counts, though it isn't suggested again.
    private func note(_ passage: HeardPassage) {
        latestAt = now()
        if let latest {
            // "John chapter 3" while on John 3:16 doesn't lose the verse.
            if passage.startVerse == nil, latest.book == passage.book, latest.chapter == passage.chapter { return }
            // The reference said after its words is surer than the words were.
            if latest.citation == passage.citation, latest.source == .reference || passage.source == .quote { return }
        }
        latest = passage
    }

    private func suggest(_ passage: HeardPassage, heard: String) {
        note(passage)
        let time = now()
        // A partial "John 3" becomes "John 3:16" a moment later: replace rather than add.
        if let latest = suggestions.first, time.timeIntervalSince(latest.time) < 6, latest.passage.book == passage.book,
           latest.passage.chapter == passage.chapter, latest.passage.startVerse == nil || latest.passage == passage {
            suggestions[0] = Suggestion(passage: passage, heard: heard, time: latest.time)
            return
        }
        if suggestions.contains(where: { $0.passage.citation == passage.citation && time.timeIntervalSince($0.time) < Self.repeatWindow }) {
            return
        }
        suggestions.insert(Suggestion(passage: passage, heard: heard, time: time), at: 0)
        if suggestions.count > Self.maxSuggestions { suggestions.removeLast(suggestions.count - Self.maxSuggestions) }
    }

    public func dismiss(_ suggestion: Suggestion) { suggestions.removeAll { $0.id == suggestion.id } }
    public func clearSuggestions() { suggestions.removeAll() }

    /// The verses for a suggestion, and which one to start on: one verse brings its chapter,
    /// a range brings just that range, a chapter starts at verse 1.
    public static func verses(for passage: HeardPassage, translation: BibleTranslation) -> (verses: [ScriptureVerse], start: Int) {
        let chapter = BibleEngine.shared.getVersesForChapter(book: passage.book, chapter: passage.chapter, translation: translation)
        guard let start = passage.startVerse else { return (chapter, 0) }
        if let end = passage.endVerse {
            return (chapter.filter { $0.verse >= start && $0.verse <= end }, 0)
        }
        return (chapter, chapter.firstIndex { $0.verse >= start } ?? 0)
    }

    // MARK: Captions

    /// The last words, as at most two lines of about 42 characters. Lines fill from the newest
    /// word backwards, so the line being read is never a lone word.
    static func captionText(_ words: [Substring], lineLength: Int = 42) -> String {
        var lines: [String] = [], line = ""
        for word in words.reversed() {
            if line.count + word.count + 1 > lineLength, !line.isEmpty {
                lines.insert(line, at: 0)
                if lines.count == 2 { break }
                line = ""
            }
            line = word + (line.isEmpty ? "" : " ") + line
        }
        if lines.count < 2, !line.isEmpty { lines.insert(line, at: 0) }
        return lines.suffix(2).joined(separator: "\n")
    }

    private func updateCaption(_ words: [Substring]) {
        caption = Self.captionText(words)
        captionTask?.cancel()
        captionTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.captionHold * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.caption = ""
        }
    }
}
