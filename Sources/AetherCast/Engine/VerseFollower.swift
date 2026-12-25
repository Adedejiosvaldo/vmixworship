import Foundation
import Combine

/// Acts on the passages `VerseFinder` hears: goes to each in the Bible, cued in Preview, and in
/// Live mode puts spoken references on the screen. It never interrupts the operator, and never
/// lifts Blackout, Hide Text or the logo.
@MainActor
final class VerseFollower {
    static let shared = VerseFollower(finder: .shared, appState: .shared)

    /// The Bible pane, while it's showing.
    struct Pane {
        let id: UUID
        /// Goes to a passage and cues it.
        var open: (HeardPassage) -> Void
        var setTranslation: (BibleTranslation) -> Void
    }

    var pane: Pane?
    /// The translation the Bible pane is on.
    var translation: BibleTranslation = .kjv
    /// When the operator last typed in the Bible pane, or chose a verse there.
    var lastTyped = Date.distantPast
    var lastChose = Date.distantPast

    /// How long the operator must have stopped typing.
    var typingPause: TimeInterval = 3
    /// A passage must stay the same this long before it goes live: "John 3" is often on its way to
    /// "John 3:16", and numbers get corrected as they're heard.
    var settle: TimeInterval = 1.2
    /// A passage that couldn't go live by then is old news.
    var tooLate: TimeInterval = 8

    private let finder: VerseFinder
    private let appState: AppState
    private var watching: AnyCancellable?
    private var task: Task<Void, Never>?
    /// What this put on the screen last.
    private var sentLive: String?

    init(finder: VerseFinder, appState: AppState) {
        self.finder = finder
        self.appState = appState
        watching = finder.$latest.dropFirst().sink { [weak self] passage in
            self?.sentLive = nil
            if let passage { self?.follow(passage) } else { self?.task?.cancel() }
        }
        finder.onTranslation = { [weak self] code in self?.change(to: code) }
    }

    var isActive: Bool { finder.isListening && finder.isFollowing && finder.mode != .suggest }

    /// Only a verse that was named goes live by itself. A quote is a guess, and a whole chapter
    /// is usually about to become a verse.
    static func mayGoLive(_ passage: HeardPassage) -> Bool {
        passage.source == .reference && passage.startVerse != nil
    }

    private func follow(_ passage: HeardPassage) {
        task?.cancel()
        guard isActive else { return }
        let heard = Date(), onScreen = appState.fusion.activeItem?.id
        task = Task { [weak self] in
            while let self, self.pane != nil, Date().timeIntervalSince(self.lastTyped) < self.typingPause {
                try? await Task.sleep(nanoseconds: 100_000_000)
                if Task.isCancelled { return }
            }
            guard let self, self.isActive, !Task.isCancelled else { return }
            self.pane?.open(passage)
            await self.goLive(passage, heard: heard, onScreen: onScreen)
        }
    }

    private func goLive(_ passage: HeardPassage, heard: Date, onScreen: UUID?) async {
        guard finder.mode == .live, Self.mayGoLive(passage) else { return }
        let opened = Date()
        try? await Task.sleep(nanoseconds: UInt64(settle * 1_000_000_000))
        while !Task.isCancelled {
            let fusion = appState.fusion
            // The operator did something meanwhile: it's theirs.
            guard isActive, finder.mode == .live, Date().timeIntervalSince(heard) < tooLate,
                  lastChose < opened, lastTyped < opened, fusion.activeItem?.id == onScreen,
                  !fusion.isBlackout, !fusion.isTextCleared, !fusion.isLogoActive, fusion.slideForwarder == nil else { return }
            let (verses, start) = VerseFinder.verses(for: passage, translation: translation)
            if !verses.isEmpty {
                sentLive = passage.citation
                let mode = UserDefaults.standard.string(forKey: "scriptureSendMode")
                if mode == ScriptureSendMode.lowerThird.rawValue {
                    appState.projectScriptureLowerThird(verses, startIndex: start)
                } else {
                    appState.projectScriptureFullScreen(verses, startIndex: start)
                }
                return
            }
            // A translation read online is still arriving.
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    /// "Read that in the ASV."
    private func change(to code: String) {
        guard isActive, let wanted = BibleTranslation.allCases.first(where: { $0.code == code }), wanted != translation else { return }
        translation = wanted
        pane?.setTranslation(wanted)
        // What's on the screen changes too, if it was put there by this.
        guard let latest = finder.latest, sentLive == latest.citation else { return }
        let onScreen = appState.fusion.activeItem?.id
        task?.cancel()
        task = Task { [weak self] in await self?.goLive(latest, heard: Date(), onScreen: onScreen) }
    }
}
