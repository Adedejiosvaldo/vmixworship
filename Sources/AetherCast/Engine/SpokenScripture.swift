import Foundation

/// A passage someone said, checked against the Bible.
public struct HeardPassage: Hashable, Sendable {
    public var book: String
    public var chapter: Int
    /// nil when only the chapter was said ("turn to Romans eight").
    public var startVerse: Int?
    public var endVerse: Int?
    /// How it was found.
    public var source: Source
    public enum Source: Hashable, Sendable { case reference, quote }

    public init(book: String, chapter: Int, startVerse: Int?, endVerse: Int? = nil, source: Source) {
        self.book = book
        self.chapter = chapter
        self.startVerse = startVerse
        self.endVerse = endVerse
        self.source = source
    }

    public var citation: String {
        guard let start = startVerse else { return "\(book) \(chapter)" }
        if let end = endVerse, end != start { return "\(book) \(chapter):\(start)-\(end)" }
        return "\(book) \(chapter):\(start)"
    }
}

/// Finds Bible references in speech: "John chapter three verse sixteen", "first Corinthians
/// thirteen four to seven", "turn with me to Romans 8", "Psalm 23". Everything is checked
/// against the real chapter and verse counts, so ordinary sentences don't produce references.
public struct SpokenReferenceParser: Sendable {
    /// Chapters per book, and verses per chapter, to check what was heard.
    public var chapters: @Sendable (String) -> Int
    public var verses: @Sendable (String, Int) -> Int

    public init(chapters: @escaping @Sendable (String) -> Int, verses: @escaping @Sendable (String, Int) -> Int) {
        self.chapters = chapters
        self.verses = verses
    }

    /// The real Bible.
    public static var bible: SpokenReferenceParser {
        let engine = BibleEngine.shared
        let counts = Dictionary(uniqueKeysWithValues: engine.books.map { ($0.name, $0.totalChapters) })
        return SpokenReferenceParser(chapters: { counts[$0] ?? 0 },
                                     verses: { engine.verseCount(book: $0, chapter: $1) })
    }

    // MARK: Books

    /// Spoken names for each book, longest first so "first john" wins over "john".
    static let bookNames: [(words: [String], book: String)] = {
        var names: [(String, String)] = [
            ("genesis", "Genesis"), ("exodus", "Exodus"), ("leviticus", "Leviticus"), ("numbers", "Numbers"),
            ("deuteronomy", "Deuteronomy"), ("joshua", "Joshua"), ("judges", "Judges"), ("ruth", "Ruth"),
            ("ezra", "Ezra"), ("nehemiah", "Nehemiah"), ("esther", "Esther"), ("job", "Job"),
            ("psalm", "Psalms"), ("psalms", "Psalms"), ("proverbs", "Proverbs"), ("proverb", "Proverbs"),
            ("ecclesiastes", "Ecclesiastes"), ("song of solomon", "Song of Solomon"), ("song of songs", "Song of Solomon"),
            ("songs of solomon", "Song of Solomon"), ("isaiah", "Isaiah"), ("jeremiah", "Jeremiah"),
            ("lamentations", "Lamentations"), ("ezekiel", "Ezekiel"), ("daniel", "Daniel"), ("hosea", "Hosea"),
            ("joel", "Joel"), ("amos", "Amos"), ("obadiah", "Obadiah"), ("jonah", "Jonah"), ("micah", "Micah"),
            ("nahum", "Nahum"), ("habakkuk", "Habakkuk"), ("zephaniah", "Zephaniah"), ("haggai", "Haggai"),
            ("zechariah", "Zechariah"), ("malachi", "Malachi"), ("matthew", "Matthew"), ("mark", "Mark"),
            ("luke", "Luke"), ("john", "John"), ("acts", "Acts"), ("acts of the apostles", "Acts"),
            ("romans", "Romans"), ("galatians", "Galatians"), ("ephesians", "Ephesians"),
            ("philippians", "Philippians"), ("colossians", "Colossians"), ("titus", "Titus"),
            ("philemon", "Philemon"), ("hebrews", "Hebrews"), ("james", "James"), ("jude", "Jude"),
            ("revelation", "Revelation"), ("revelations", "Revelation"), ("the revelation", "Revelation"),
        ]
        let numbered: [(String, [Int])] = [
            ("samuel", [1, 2]), ("kings", [1, 2]), ("chronicles", [1, 2]), ("corinthians", [1, 2]),
            ("thessalonians", [1, 2]), ("timothy", [1, 2]), ("peter", [1, 2]), ("john", [1, 2, 3]),
        ]
        let ordinals = [1: ["first", "1st", "1", "one", "i"], 2: ["second", "2nd", "2", "two", "ii"], 3: ["third", "3rd", "3", "three", "iii"]]
        for (name, numbers) in numbered {
            let canonical = name.prefix(1).uppercased() + name.dropFirst()
            for n in numbers {
                for word in ordinals[n]! { names.append(("\(word) \(name)", "\(n) \(canonical)")) }
                names.append(("\(["first", "second", "third"][n - 1]) book of \(name)", "\(n) \(canonical)"))
            }
        }
        return names.map { (words: $0.0.split(separator: " ").map(String.init), book: $0.1) }
            .sorted { $0.words.count > $1.words.count }
    }()

    /// Book names that are also everyday words. They count only with "chapter" or "book of" in front.
    static let everydayWords: Set<String> = ["job", "mark", "acts", "numbers", "james", "john", "ruth", "jude", "judges", "amos", "joel", "luke", "titus"]

    // MARK: Numbers

    static let units: [String: Int] = [
        "zero": 0, "oh": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
        "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16,
        "seventeen": 17, "eighteen": 18, "nineteen": 19,
        "first": 1, "second": 2, "third": 3, "fourth": 4, "fifth": 5, "sixth": 6, "seventh": 7, "eighth": 8, "ninth": 9, "tenth": 10,
    ]
    static let tens: [String: Int] = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90]

    /// Reads a number at `i` ("119", "one hundred and nineteen", "twenty-three", "a hundred"),
    /// returning it and how many words it used.
    static func number(_ words: [String], at i: Int) -> (Int, Int)? {
        guard i < words.count else { return nil }
        if let n = Int(words[i]) { return (n, 1) }
        var j = i, total = 0, used = false
        if words[j] == "a" || words[j] == "one", j + 1 < words.count, words[j + 1] == "hundred" { total = 100; j += 2; used = true }
        else if let u = units[words[j]], j + 1 < words.count, words[j + 1] == "hundred", u > 0, u < 10 { total = u * 100; j += 2; used = true }
        if used, j < words.count, words[j] == "and" { j += 1 }
        if j < words.count, let t = tens[words[j]] {
            total += t; j += 1; used = true
            if j < words.count, let u = units[words[j]], u > 0, u < 10 { total += u; j += 1 }
        } else if j < words.count, let u = units[words[j]], !(used && u == 0) {
            // An ordinal like "first" only counts on its own.
            total += u; j += 1; used = true
        }
        if !used { return nil }
        // "and" taken after "hundred" but nothing followed: give it back.
        if j > i, words[j - 1] == "and" { j -= 1 }
        return (total, j - i)
    }

    /// Lower case, digits split from colons ("3:16" → "3 : 16"), hyphens and punctuation as spaces.
    static func words(_ text: String) -> [String] {
        var cleaned = text.lowercased()
        cleaned = cleaned.replacingOccurrences(of: "–", with: " to ").replacingOccurrences(of: "—", with: " ")
        cleaned = cleaned.replacingOccurrences(of: #"(\d)\s*-\s*(\d)"#, with: "$1 to $2", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: #"(\d)\s*:\s*(\d)"#, with: "$1 : $2", options: .regularExpression)
        cleaned = cleaned.replacingOccurrences(of: "-", with: " ")
        cleaned = cleaned.replacingOccurrences(of: #"[^a-z0-9: ]"#, with: " ", options: .regularExpression)
        return cleaned.split(separator: " ").map(String.init)
    }

    // MARK: Parsing

    /// Every reference in the text, in order. After `context`, "verse 10" means verse 10 of
    /// that chapter, and "chapter 4 verse 10" that book. References starting in the first
    /// `skipping` words are left out: "first" may have been cut from "first John 3:16".
    public func references(in text: String, after context: HeardPassage? = nil, skipping: Int = 0) -> [HeardPassage] {
        let w = Self.words(text)
        var found: [HeardPassage] = []
        var i = 0
        while i < w.count {
            if let (passage, used) = reference(w, at: i) ?? followUp(w, at: i, after: found.last ?? context) {
                if i >= skipping { found.append(passage) }
                i += used
            } else {
                i += 1
            }
        }
        return found
    }

    private func reference(_ w: [String], at start: Int) -> (HeardPassage, Int)? {
        var i = start
        var introduced = false
        if i + 2 < w.count, w[i] == "the", w[i + 1] == "book", w[i + 2] == "of" { i += 3; introduced = true }
        else if i + 1 < w.count, w[i] == "book", w[i + 1] == "of" { i += 2; introduced = true }
        guard let name = Self.bookNames.first(where: { name in
            i + name.words.count <= w.count && Array(w[i..<(i + name.words.count)]) == name.words
        }) else { return nil }
        i += name.words.count
        let maxChapter = chapters(name.book)
        guard maxChapter > 0 else { return nil }

        var saidChapter = false
        if i < w.count, w[i] == "chapter" { i += 1; saidChapter = true }
        // Books with one chapter: "Jude verse three".
        var chapter = 1
        if maxChapter == 1, i < w.count, w[i] == "verse" || w[i] == "verses" {
            // chapter stays 1
        } else {
            guard let (c, used) = Self.number(w, at: i), c >= 1 else { return nil }
            chapter = c
            i += used
        }
        if Self.everydayWords.contains(name.words.joined(separator: " ")), !(saidChapter || introduced) {
            // "John 3 16" is fine; "James 3" on its own could be anything.
            let colon = i < w.count && w[i] == ":"
            let verseWord = i < w.count && (w[i] == "verse" || w[i] == "verses")
            guard colon || verseWord || Self.number(w, at: i) != nil else { return nil }
        }
        guard chapter <= maxChapter else {
            // "Jude 3" means verse 3 of the only chapter.
            if maxChapter == 1, chapter <= verses(name.book, 1) {
                return (HeardPassage(book: name.book, chapter: 1, startVerse: chapter, endVerse: nil, source: .reference), i - start)
            }
            return nil
        }
        var passage = HeardPassage(book: name.book, chapter: chapter, startVerse: nil, endVerse: nil, source: .reference)

        // Verse: ":" 16, "verse 16", "verses 4 to 7", or just "16" after the chapter.
        var j = i
        if j < w.count, w[j] == ":" || w[j] == "verse" || w[j] == "verses" || w[j] == "and" { j += 1 }
        if j < w.count, w[j] == "verse" || w[j] == "verses" { j += 1 }
        if let next = readVerses(w, at: j, into: &passage) { i = next }
        return (passage, i - start)
    }

    /// "verse 10", "verses 4 to 7" or "chapter 4 verse 10", after a reference.
    private func followUp(_ w: [String], at start: Int, after context: HeardPassage?) -> (HeardPassage, Int)? {
        guard let context else { return nil }
        var i = start, chapter = context.chapter
        if w[i] == "chapter" {
            guard let (c, used) = Self.number(w, at: i + 1), c >= 1, c <= chapters(context.book) else { return nil }
            chapter = c
            i += 1 + used
        }
        guard i < w.count, w[i] == "verse" || w[i] == "verses" else { return nil }
        var passage = HeardPassage(book: context.book, chapter: chapter, startVerse: nil, source: .reference)
        guard let next = readVerses(w, at: i + 1, into: &passage) else { return nil }
        // "verse two of the hymn"
        if next < w.count, w[next] == "of" { return nil }
        return (passage, next - start)
    }

    /// Reads "16" or "4 to 7" at `start`, if the chapter has them. Returns where it ends.
    private func readVerses(_ w: [String], at start: Int, into passage: inout HeardPassage) -> Int? {
        let verseCount = verses(passage.book, passage.chapter)
        var j = start
        if let (v, used) = Self.number(w, at: j), v >= 1, v <= verseCount {
            passage.startVerse = v
            j += used
            if j < w.count, ["to", "through", "thru", "till", "until"].contains(w[j]) || (w[j] == "and" && j + 1 < w.count && Self.number(w, at: j + 1) != nil) {
                var k = j + 1
                if k < w.count, w[k] == "verse" { k += 1 }
                if let (e, used2) = Self.number(w, at: k), e > v, e <= verseCount {
                    passage.endVerse = e
                    j = k + used2
                }
            }
            return j
        }
        return nil
    }

    // MARK: Translations

    /// Other ways people say the bundled ones.
    static let translationNames: [String: [String]] = [
        "KJV": ["king james"], "ASV": ["american standard"], "BSB": ["berean standard", "berean bible"], "WEB": ["world english"],
        "NHEB": ["new heart"], "BBE": ["basic english"], "YLT": ["young s literal", "youngs literal"], "DBY": ["darby translation", "darby bible"],
        "WBT": ["webster s bible", "websters bible"], "DRC": ["douay rheims"], "GNV": ["geneva bible"],
    ]
    /// Codes that are also words.
    static let everydayCodes: Set<String> = ["web", "net", "the", "one", "amp"]

    /// The translation asked for last: "read that in the ASV", "in King James".
    /// `translations` is each one's code and full name.
    static func translation(in text: String, of translations: [(code: String, name: String)]) -> String? {
        let w = words(text)
        var best: (at: Int, code: String)?
        for (code, name) in translations {
            let short = words(code).joined()
            var phrases = (translationNames[code] ?? []).map { $0.split(separator: " ").map(String.init) }
            if short.count >= 3, !everydayCodes.contains(short) { phrases += [[short], short.map(String.init)] }
            var full = words(name)
            if full.count >= 2 { phrases.append(full) }
            if full.count >= 3, ["version", "bible", "translation"].contains(full.last) { full.removeLast(); phrases.append(full) }
            for phrase in phrases where phrase.count <= w.count {
                for i in 0...(w.count - phrase.count) where Array(w[i..<(i + phrase.count)]) == phrase {
                    let before = i > 0 && w[i - 1] == "the" ? i - 2 : i - 1
                    guard before >= 0, ["in", "from", "to"].contains(w[before]) else { continue }
                    if best == nil || i > best!.at { best = (i, code) }
                }
            }
        }
        return best?.code
    }
}

// MARK: - Quotes

/// Recognises a verse from its words, without the reference: "for God so loved the world
/// that he gave his only begotten son". Built once per translation from three-word runs.
public final class VerseQuoteIndex: @unchecked Sendable {
    struct Entry { let book: String; let chapter: Int; let verse: Int; let runs: Int }
    private var entries: [Entry] = []
    private var index: [Int: [Int32]] = [:]

    /// At least this many runs of three words in a row must match.
    static let minimumRuns = 4

    public init(verses: [(book: String, chapter: Int, verse: Int, text: String)]) {
        entries.reserveCapacity(verses.count)
        for (n, v) in verses.enumerated() {
            let runs = Self.runs(v.text)
            entries.append(Entry(book: v.book, chapter: v.chapter, verse: v.verse, runs: runs.count))
            for run in Set(runs) { index[run, default: []].append(Int32(n)) }
        }
        // Runs found in hundreds of verses ("and it came", "the lord said") say nothing.
        index = index.filter { $0.value.count <= 40 }
    }

    static func runs(_ text: String) -> [Int] {
        let w = SpokenReferenceParser.words(text).filter { $0 != ":" }
        guard w.count >= 3 else { return [] }
        return (0...(w.count - 3)).map { "\(w[$0]) \(w[$0 + 1]) \(w[$0 + 2])".hashValue }
    }

    /// The verse the speech is quoting, if one stands out clearly.
    public func match(_ speech: String) -> HeardPassage? {
        var votes: [Int32: Int] = [:]
        for run in Set(Self.runs(speech)) {
            for entry in index[run] ?? [] { votes[entry, default: 0] += 1 }
        }
        let ranked = votes.sorted { $0.value > $1.value }
        guard let best = ranked.first, best.value >= Self.minimumRuns else { return nil }
        let entry = entries[Int(best.key)]
        // Enough of the verse itself, and clearly ahead of the next candidate.
        guard Double(best.value) >= Double(entry.runs) * 0.4 || best.value >= 8 else { return nil }
        if ranked.count > 1, Double(ranked[1].value) > Double(best.value) * 0.8 {
            // Two verses equally likely (a parallel passage): only if they're neighbours.
            let other = entries[Int(ranked[1].key)]
            guard other.book == entry.book, other.chapter == entry.chapter, abs(other.verse - entry.verse) <= 1 else { return nil }
        }
        return HeardPassage(book: entry.book, chapter: entry.chapter, startVerse: entry.verse, endVerse: nil, source: .quote)
    }
}
