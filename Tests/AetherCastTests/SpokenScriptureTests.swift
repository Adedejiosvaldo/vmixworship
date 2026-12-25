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
