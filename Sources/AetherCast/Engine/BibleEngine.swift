import Foundation

public final class BibleEngine: Sendable {
    public static let shared = BibleEngine()
    
    // In-memory catalog of scripture verses across KJV, ASV, WEB
    private let verses: [ScriptureVerse]
    
    // Canonical book aliases map
    private let bookAliases: [String: String] = [
        "gen": "Genesis", "genesis": "Genesis",
        "exo": "Exodus", "exodus": "Exodus",
        "ps": "Psalms", "psa": "Psalms", "psalm": "Psalms", "psalms": "Psalms",
        "prov": "Proverbs", "proverbs": "Proverbs", "pr": "Proverbs",
        "isa": "Isaiah", "isaiah": "Isaiah",
        "jer": "Jeremiah", "jeremiah": "Jeremiah",
        "matt": "Matthew", "mat": "Matthew", "matthew": "Matthew", "mt": "Matthew",
        "mark": "Mark", "mk": "Mark",
        "luke": "Luke", "lk": "Luke",
        "john": "John", "jn": "John", "jhn": "John",
        "acts": "Acts", "act": "Acts",
        "rom": "Romans", "romans": "Romans", "ro": "Romans",
        "1cor": "1 Corinthians", "1 cor": "1 Corinthians", "1 corinthians": "1 Corinthians",
        "2cor": "2 Corinthians", "2 cor": "2 Corinthians", "2 corinthians": "2 Corinthians",
        "gal": "Galatians", "galatians": "Galatians",
        "eph": "Ephesians", "ephesians": "Ephesians",
        "phil": "Philippians", "philippians": "Philippians", "php": "Philippians",
        "col": "Colossians", "colossians": "Colossians",
        "1thess": "1 Thessalonians", "1 th": "1 Thessalonians",
        "2thess": "2 Thessalonians", "2 th": "2 Thessalonians",
        "1tim": "1 Timothy", "1 timothy": "1 Timothy",
        "2tim": "2 Timothy", "2 timothy": "2 Timothy",
        "heb": "Hebrews", "hebrews": "Hebrews",
        "james": "James", "jas": "James",
        "1pet": "1 Peter", "1 peter": "1 Peter",
        "2pet": "2 Peter", "2 peter": "2 Peter",
        "1jn": "1 John", "1 john": "1 John",
        "rev": "Revelation", "revelation": "Revelation", "apoc": "Revelation"
    ]
    
    public init() {
        var list: [ScriptureVerse] = []
        
        // Genesis 1
        list.append(ScriptureVerse(book: "Genesis", chapter: 1, verse: 1, text: "In the beginning God created the heaven and the earth.", translation: .kjv))
        list.append(ScriptureVerse(book: "Genesis", chapter: 1, verse: 2, text: "And the earth was without form, and void; and darkness was upon the face of the deep. And the Spirit of God moved upon the face of the waters.", translation: .kjv))
        list.append(ScriptureVerse(book: "Genesis", chapter: 1, verse: 3, text: "And God said, Let there be light: and there was light.", translation: .kjv))
        
        // Psalms 23
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 1, text: "The LORD is my shepherd; I shall not want.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 2, text: "He maketh me to lie down in green pastures: he leadeth me beside the still waters.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 3, text: "He restoreth my soul: he leadeth me in the paths of righteousness for his name's sake.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 4, text: "Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 5, text: "Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 23, verse: 6, text: "Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.", translation: .kjv))
        
        // Psalms 91
        list.append(ScriptureVerse(book: "Psalms", chapter: 91, verse: 1, text: "He that dwelleth in the secret place of the most High shall abide under the shadow of the Almighty.", translation: .kjv))
        list.append(ScriptureVerse(book: "Psalms", chapter: 91, verse: 2, text: "I will say of the LORD, He is my refuge and my fortress: my God; in him will I trust.", translation: .kjv))
        
        // Proverbs 3:5-6
        list.append(ScriptureVerse(book: "Proverbs", chapter: 3, verse: 5, text: "Trust in the LORD with all thine heart; and lean not unto thine own understanding.", translation: .kjv))
        list.append(ScriptureVerse(book: "Proverbs", chapter: 3, verse: 6, text: "In all thy ways acknowledge him, and he shall direct thy paths.", translation: .kjv))
        
        // Isaiah 40:31
        list.append(ScriptureVerse(book: "Isaiah", chapter: 40, verse: 31, text: "But they that wait upon the LORD shall renew their strength; they shall mount up with wings as eagles; they shall run, and not be weary; and they shall walk, and not faint.", translation: .kjv))
        
        // Matthew 28:19-20
        list.append(ScriptureVerse(book: "Matthew", chapter: 28, verse: 19, text: "Go ye therefore, and teach all nations, baptizing them in the name of the Father, and of the Son, and of the Holy Ghost:", translation: .kjv))
        list.append(ScriptureVerse(book: "Matthew", chapter: 28, verse: 20, text: "Teaching them to observe all things whatsoever I have commanded you: and, lo, I am with you alway, even unto the end of the world. Amen.", translation: .kjv))
        
        // John 3:16-18
        list.append(ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.", translation: .kjv))
        list.append(ScriptureVerse(book: "John", chapter: 3, verse: 17, text: "For God sent not his Son into the world to condemn the world; but that the world through him might be saved.", translation: .kjv))
        list.append(ScriptureVerse(book: "John", chapter: 3, verse: 18, text: "He that believeth on him is not condemned: but he that believeth not is condemned already, because he hath not believed in the name of the only begotten Son of God.", translation: .kjv))
        
        // John 14:6
        list.append(ScriptureVerse(book: "John", chapter: 14, verse: 6, text: "Jesus saith unto him, I am the way, the truth, and the life: no man cometh unto the Father, but by me.", translation: .kjv))
        
        // Romans 8:28, 31, 38-39
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 28, text: "And we know that all things work together for good to them that love God, to them who are the called according to his purpose.", translation: .kjv))
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 31, text: "What shall we then say to these things? If God be for us, who can be against us?", translation: .kjv))
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 38, text: "For I am persuaded, that neither death, nor life, nor angels, nor principalities, nor powers, nor things present, nor things to come,", translation: .kjv))
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 39, text: "Nor height, nor depth, nor any other creature, shall be able to separate us from the love of God, which is in Christ Jesus our Lord.", translation: .kjv))
        
        // 1 Corinthians 13:4-7
        list.append(ScriptureVerse(book: "1 Corinthians", chapter: 13, verse: 4, text: "Charity suffereth long, and is kind; charity envieth not; charity vaunteth not itself, is not puffed up,", translation: .kjv))
        list.append(ScriptureVerse(book: "1 Corinthians", chapter: 13, verse: 5, text: "Doth not behave itself unseemly, seeketh not her own, is not easily provoked, thinketh no evil;", translation: .kjv))
        list.append(ScriptureVerse(book: "1 Corinthians", chapter: 13, verse: 6, text: "Rejoiceth not in iniquity, but rejoiceth in the truth;", translation: .kjv))
        list.append(ScriptureVerse(book: "1 Corinthians", chapter: 13, verse: 7, text: "Beareth all things, believeth all things, hopeth all things, endureth all things.", translation: .kjv))
        
        // Philippians 4:6-7, 13
        list.append(ScriptureVerse(book: "Philippians", chapter: 4, verse: 6, text: "Be careful for nothing; but in every thing by prayer and supplication with thanksgiving let your requests be made known unto God.", translation: .kjv))
        list.append(ScriptureVerse(book: "Philippians", chapter: 4, verse: 7, text: "And the peace of God, which passeth all understanding, shall keep your hearts and minds through Christ Jesus.", translation: .kjv))
        list.append(ScriptureVerse(book: "Philippians", chapter: 4, verse: 13, text: "I can do all things through Christ which strengtheneth me.", translation: .kjv))
        
        // 2 Timothy 1:7
        list.append(ScriptureVerse(book: "2 Timothy", chapter: 1, verse: 7, text: "For God hath not given us the spirit of fear; but of power, and of love, and of a sound mind.", translation: .kjv))
        
        // Hebrews 11:1
        list.append(ScriptureVerse(book: "Hebrews", chapter: 11, verse: 1, text: "Now faith is the substance of things hoped for, the evidence of things not seen.", translation: .kjv))
        
        // Add ASV & WEB parallel equivalents for John 3:16 and Romans 8:28
        list.append(ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth on him should not perish, but have eternal life.", translation: .asv))
        list.append(ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "For God so loved the world, that he gave his one and only Son, that whoever believes in him should not perish, but have eternal life.", translation: .web))
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 28, text: "And we know that to them that love God all things work together for good, even to them that are called according to his purpose.", translation: .asv))
        list.append(ScriptureVerse(book: "Romans", chapter: 8, verse: 28, text: "We know that all things work together for good for those who love God, to those who are called according to his purpose.", translation: .web))
        
        self.verses = list
    }
    
    // Natural reference parser: parses "John 3:16", "Jn 3:16-18", "Psalm 23", "Rom 8:28"
    public func parseReference(_ input: String, translation: BibleTranslation = .kjv) -> ScriptureQuery? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        
        // Regex pattern: ([0-9]?\s*[A-Za-z]+)\s+([0-9]+)(?::([0-9]+)(?:-([0-9]+))?)?
        let pattern = #"^([0-9]?\s*[A-Za-z]+)\s+([0-9]+)(?::([0-9]+)(?:-([0-9]+))?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsString = trimmed as NSString
        let results = regex.matches(in: trimmed, range: NSRange(location: 0, length: nsString.length))
        
        guard let match = results.first else {
            // Check if just book name e.g. "Psalm 23"
            return fallbackParse(trimmed, translation: translation)
        }
        
        let bookRaw = nsString.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces).lowercased()
        let chapterStr = nsString.substring(with: match.range(at: 2))
        guard let chapter = Int(chapterStr) else { return nil }
        
        var startVerse = 1
        var endVerse = 999
        
        if match.range(at: 3).location != NSNotFound {
            let startStr = nsString.substring(with: match.range(at: 3))
            startVerse = Int(startStr) ?? 1
            if match.range(at: 4).location != NSNotFound {
                let endStr = nsString.substring(with: match.range(at: 4))
                endVerse = Int(endStr) ?? startVerse
            } else {
                endVerse = startVerse
            }
        }
        
        let canonicalBook = bookAliases[bookRaw] ?? bookAliases[bookRaw.replacingOccurrences(of: " ", with: "")] ?? bookRaw.capitalized
        return ScriptureQuery(book: canonicalBook, chapter: chapter, startVerse: startVerse, endVerse: endVerse, translation: translation)
    }
    
    private func fallbackParse(_ input: String, translation: BibleTranslation) -> ScriptureQuery? {
        // e.g. "Psalm 23" without colon
        let parts = input.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        if parts.count >= 2, let chapter = Int(parts.last!) {
            let bookPart = parts.dropLast().joined(separator: " ").lowercased()
            let canonicalBook = bookAliases[bookPart] ?? bookAliases[bookPart.replacingOccurrences(of: " ", with: "")] ?? bookPart.capitalized
            return ScriptureQuery(book: canonicalBook, chapter: chapter, startVerse: 1, endVerse: 999, translation: translation)
        }
        return nil
    }
    
    public func fetchVerses(query: ScriptureQuery) -> [ScriptureVerse] {
        verses.filter { v in
            v.book.caseInsensitiveCompare(query.book) == .orderedSame &&
            v.chapter == query.chapter &&
            v.verse >= query.startVerse &&
            v.verse <= query.endVerse &&
            v.translation == query.translation
        }.sorted { $0.verse < $1.verse }
    }
    
    public func searchScriptures(text: String, translation: BibleTranslation = .kjv) -> [ScriptureVerse] {
        let q = text.lowercased().trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return [] }
        return verses.filter { v in
            v.translation == translation &&
            (v.text.lowercased().contains(q) || v.referenceDisplay.lowercased().contains(q))
        }
    }
    
    public var allVerses: [ScriptureVerse] {
        verses
    }
}
