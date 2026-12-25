import Foundation
import Speech
import Testing
@testable import AetherCast

@Suite("Hearing Bible references")
struct SpokenScriptureTests {
    let parser = SpokenReferenceParser.bible

    func heard(_ text: String) -> [String] { parser.references(in: text).map(\.citation) }

    @Test("Ordinary ways preachers say references", arguments: [
        ("John chapter three verse sixteen", "John 3:16"),
        ("john 3 16", "John 3:16"),
        ("John 3:16", "John 3:16"),
        ("turn with me to Romans chapter eight", "Romans 8"),
        ("first Corinthians thirteen verses four to seven", "1 Corinthians 13:4-7"),
        ("1st Corinthians 13:4-7", "1 Corinthians 13:4-7"),
        ("second Timothy two fifteen", "2 Timothy 2:15"),
        ("Psalm twenty three", "Psalms 23"),
        ("Psalm one hundred and nineteen verse one hundred and five", "Psalms 119:105"),
        ("psalms 119 105", "Psalms 119:105"),
        ("Proverbs three five and six", "Proverbs 3:5-6"),
        ("Jeremiah twenty-nine eleven", "Jeremiah 29:11"),
        ("the book of Job chapter one", "Job 1"),
        ("third John verse four", "3 John 1:4"),
        ("Jude verse twenty four", "Jude 1:24"),
        ("Revelations twenty one verse four", "Revelation 21:4"),
        ("Song of Solomon two four", "Song of Solomon 2:4"),
        ("Isaiah 40 verses 28 through 31", "Isaiah 40:28-31"),
    ])
    func spokenForms(_ said: String, _ expected: String) {
        #expect(heard(said) == [expected], "\(said)")
    }

    @Test("Several references in one sentence")
    func several() {
        #expect(heard("compare Romans 3 23 with Romans 6 23") == ["Romans 3:23", "Romans 6:23"])
    }

    @Test("Everyday speech doesn't turn into references", arguments: [
        "in the first place we need to pray",
        "Mark my words, he will come",
        "James and John went fishing",
        "great job everyone, three cheers",
        "the numbers don't lie",
        "Acts of kindness matter",
        "John said three things",
        "Genesis is where it all begins",
        "Psalm",
        "Romans chapter ninety",        // there's no chapter 90
    ])
    func noFalseAlarms(_ said: String) {
        #expect(heard(said).isEmpty, "\(said) → \(heard(said))")
    }

    @Test("A verse past the end of the chapter isn't kept, but the chapter is")
    func versePastEnd() {
        #expect(heard("John 3 99") == ["John 3"])
    }

    @Test("Numbers said as words")
    func numberWords() {
        let n = { SpokenReferenceParser.number(SpokenReferenceParser.words($0), at: 0)?.0 }
        #expect(n("sixteen") == 16)
        #expect(n("twenty three") == 23)
        #expect(n("one hundred and fifty") == 150)
        #expect(n("a hundred") == 100)
        #expect(n("119") == 119)
        #expect(n("hello") == nil)
    }
}

@Suite("Recognising quoted verses")
struct VerseQuoteTests {
    static let index = VerseQuoteIndex(verses: BibleEngine.shared.allVerses(translation: .kjv))

    @Test("Well-known verses quoted without the reference", arguments: [
        ("for God so loved the world that he gave his only begotten son", "John 3:16"),
        ("the Lord is my shepherd I shall not want", "Psalms 23:1"),
        ("I can do all things through Christ which strengtheneth me", "Philippians 4:13"),
        ("trust in the Lord with all thine heart and lean not unto thine own understanding", "Proverbs 3:5"),
        // A little different from the text, as people say it.
        ("as it says, for all have sinned and come short of the glory of God, amen", "Romans 3:23"),
    ])
    func quotes(_ said: String, _ expected: String) {
        #expect(Self.index.match(said)?.citation == expected, "\(said)")
    }

    @Test("Ordinary preaching isn't mistaken for a quote", arguments: [
        "good morning church, it's so good to see you all here today",
        "let's turn our phones off and open our hearts",
        "the Lord is good",
        "and it came to pass that we went home",
    ])
    func noQuote(_ said: String) {
        #expect(Self.index.match(said) == nil, "\(said)")
    }
}

@Suite("Verse finder")
@MainActor
struct VerseFinderTests {
    @Test("Speech that grows word by word gives one suggestion, which becomes more precise")
    func growingSpeech() {
        let finder = VerseFinder(parser: .bible)
        finder.heard("turn with me to John chapter three")
        #expect(finder.suggestions.map(\.passage.citation) == ["John 3"])
        finder.heard("turn with me to John chapter three verse sixteen")
        #expect(finder.suggestions.map(\.passage.citation) == ["John 3:16"])
        finder.heard("turn with me to John chapter three verse sixteen for God so loved")
        #expect(finder.suggestions.count == 1)
    }

    @Test("The same passage isn't suggested again within 90 seconds; new ones go first")
    func repeats() {
        var clock = Date()
        let finder = VerseFinder(parser: .bible)
        finder.now = { clock }
        finder.heard("Romans eight twenty eight")
        clock += 20
        finder.heard("as Romans eight twenty eight says, and Psalm twenty three")
        #expect(finder.suggestions.map(\.passage.citation) == ["Psalms 23", "Romans 8:28"])
        clock += 20
        finder.heard("again Romans eight twenty eight")
        #expect(finder.suggestions.count == 2)
        clock += 100
        finder.heard("one more time Romans eight twenty eight")
        #expect(finder.suggestions.first?.passage.citation == "Romans 8:28")
        #expect(finder.suggestions.count == 3)
    }

    @Test("A quoted verse is suggested when quote recognition is on")
    func quoted() {
        let finder = VerseFinder(parser: .bible, quoteIndex: VerseQuoteTests.index)
        finder.recognisesQuotes = true
        finder.heard("and remember church, I can do all things through Christ which strengtheneth me")
        #expect(finder.suggestions.first?.passage.citation == "Philippians 4:13")
        #expect(finder.suggestions.first?.passage.source == .quote)
    }

    @Test("macOS answers the speech permission question on a background thread, and the app carries on")
    func permissionAnsweredInBackground() async throws {
        let finder = VerseFinder(parser: .bible)
        finder.askPermission = { reply in DispatchQueue.global().async { reply(.denied) } }
        finder.startListening()
        for _ in 0..<500 where finder.problem == nil { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(finder.problem?.contains("Speech Recognition") == true)
        #expect(!finder.isListening)
    }

    @Test("Cueing: one verse brings its chapter, a range brings just the range, a chapter starts at verse 1")
    func cueing() {
        let one = VerseFinder.verses(for: HeardPassage(book: "John", chapter: 3, startVerse: 16, source: .reference), translation: .kjv)
        #expect(one.verses.count == 36 && one.verses[one.start].verse == 16)
        let range = VerseFinder.verses(for: HeardPassage(book: "1 Corinthians", chapter: 13, startVerse: 4, endVerse: 7, source: .reference), translation: .kjv)
        #expect(range.verses.map(\.verse) == [4, 5, 6, 7] && range.start == 0)
        let chapter = VerseFinder.verses(for: HeardPassage(book: "Psalms", chapter: 23, startVerse: nil, source: .reference), translation: .web)
        #expect(chapter.verses.count == 6 && chapter.start == 0 && chapter.verses[0].translation == .web)
    }

    @Test("Captions show the last two lines")
    func captions() {
        let words = "and so brothers and sisters we come to the end of the reading and we pray together now".split(separator: " ")
        let caption = VerseFinder.captionText(words)
        let lines = caption.split(separator: "\n")
        #expect(lines.count == 2)
        #expect(lines.allSatisfy { $0.count <= 42 })
        #expect(caption.hasSuffix("pray together now"))
    }
}

@Suite("Follow-ups and translations")
struct FollowUpTests {
    let parser = SpokenReferenceParser.bible
    func after(_ text: String, _ context: HeardPassage?) -> [String] { parser.references(in: text, after: context).map(\.citation) }

    @Test("A verse on its own belongs to the last passage")
    func followUps() {
        let james = HeardPassage(book: "James", chapter: 4, startVerse: nil, source: .reference)
        #expect(after("look at verse ten", james) == ["James 4:10"])
        #expect(after("verses four to seven", james) == ["James 4:4-7"])
        #expect(after("now chapter five verse sixteen", james) == ["James 5:16"])
        #expect(after("James 4 7 and then verse 10", nil) == ["James 4:7", "James 4:10"])
        #expect(after("look at verse ten", nil).isEmpty)
        #expect(after("verse ninety nine", james).isEmpty)
        #expect(after("let us sing verse two of the hymn", james).isEmpty)
    }

    @Test("Asking for a translation")
    func translations() {
        let have = [("KJV", "King James Version"), ("ASV", "American Standard Version"), ("WEB", "World English Bible"),
                    ("YLT", "Young's Literal Translation"), ("NLT", "New Living Translation")]
        func asked(_ text: String) -> String? { SpokenReferenceParser.translation(in: text, of: have.map { (code: $0.0, name: $0.1) }) }
        #expect(asked("read that in the ASV") == "ASV")
        #expect(asked("read that in N L T please") == "NLT")
        #expect(asked("what does it say in the New Living Translation") == "NLT")
        #expect(asked("in the King James version and now from the American Standard") == "ASV")
        #expect(asked("in Young's Literal Translation") == "YLT")
        #expect(asked("caught in the web of sin") == nil)
        #expect(asked("King James was a king") == nil)
        #expect(asked("in the NIV") == nil)
    }
}

@Suite("Following the preacher", .serialized)
@MainActor
struct VerseFollowerTests {
    let finder = VerseFinder(parser: .bible, quoteIndex: VerseQuoteTests.index)
    let state = AppState(fusion: FusionEngine())
    let follower: VerseFollower
    final class Opened { var list: [String] = [] }
    let opened = Opened()

    init() {
        follower = VerseFollower(finder: finder, appState: state)
        follower.settle = 0.2
        follower.typingPause = 0.3
        let opened = opened
        follower.pane = .init(id: UUID(), open: { opened.list.append($0.citation) }, setTranslation: { opened.list.append($0.code) })
        finder.isListening = true
        finder.isFollowing = true
    }

    /// Runs with a mode, leaving the saved settings as they were.
    func with(_ mode: VerseFinder.Mode, _ work: () async throws -> Void) async rethrows {
        let d = UserDefaults.standard
        let saved = ["verseFinder.mode", "scriptureSendMode"].map { ($0, d.object(forKey: $0)) }
        defer { for (key, value) in saved { d.set(value, forKey: key) } }
        d.removeObject(forKey: "scriptureSendMode")
        finder.mode = mode
        try await work()
    }
    var live: String? { state.fusion.activeSlide?.title }
    func until(_ done: () -> Bool) async throws {
        for _ in 0..<1000 where !done() { try await Task.sleep(nanoseconds: 10_000_000) }
        #expect(done())
    }
    func wait(_ seconds: Double = 0.8) async throws { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

    @Test("Preview is the default, goes to the verse and never puts it on the screen")
    func preview() async throws {
        try await with(.preview) {
            finder.heard("turn with me to John chapter three verse sixteen")
            try await until { opened.list == ["John 3:16"] }
            try await wait()
            #expect(state.fusion.activeItem == nil)
        }
    }

    @Test("Suggest only lists; captions alone do nothing")
    func suggest() async throws {
        try await with(.suggest) {
            finder.heard("John chapter three verse sixteen")
            try await wait()
            #expect(opened.list.isEmpty && finder.suggestions.count == 1)
        }
        try await with(.live) {
            finder.isFollowing = false
            finder.heard("Romans eight twenty eight")
            try await wait()
            #expect(opened.list.isEmpty && state.fusion.activeItem == nil)
        }
    }

    @Test("Live puts a named verse on the screen once it has settled, then follows on")
    func goesLive() async throws {
        try await with(.live) {
            finder.heard("John chapter three")
            finder.heard("John chapter three verse one")
            finder.heard("John chapter three verse sixteen")
            try await until { state.fusion.activeItem != nil }
            #expect(state.fusion.activeItem?.activeSlideIndex == 15)
            #expect(opened.list.last == "John 3:16")
            finder.heard("and now verse eighteen")
            try await until { state.fusion.activeItem?.activeSlideIndex == 17 }
            let before = state.fusion.activeItem?.id
            finder.heard("read that in the ASV")
            try await until { state.fusion.activeItem?.id != before }
            #expect(opened.list.last == "ASV" && follower.translation == .asv)
            #expect(state.fusion.activeItem?.activeSlideIndex == 17)
        }
    }

    @Test("Quotes and whole chapters stop at Preview")
    func notSure() async throws {
        try await with(.live) {
            finder.recognisesQuotes = true
            finder.heard("I can do all things through Christ which strengtheneth me")
            try await until { opened.list == ["Philippians 4:13"] }
            finder.heard("turn to Romans chapter eight")
            try await until { opened.list.last == "Romans 8" }
            try await wait()
            #expect(state.fusion.activeItem == nil)
        }
    }

    @Test("Blackout stays, and what the operator does meanwhile stands")
    func operatorFirst() async throws {
        try await with(.live) {
            state.fusion.isBlackout = true
            finder.heard("John chapter three verse sixteen")
            try await wait()
            #expect(state.fusion.activeItem == nil && state.fusion.isBlackout)
            state.fusion.isBlackout = false

            finder.heard("Romans eight twenty eight")
            try await until { opened.list.last == "Romans 8:28" }
            follower.lastChose = Date()
            try await wait()
            #expect(state.fusion.activeItem == nil)

            follower.lastTyped = Date()
            finder.heard("Psalm twenty three verse one")
            try await Task.sleep(nanoseconds: 50_000_000)
            #expect(opened.list.last == "Romans 8:28", "still typing")
            try await until { opened.list.last == "Psalms 23:1" }
        }
    }
}
