import Foundation
import SQLite3

public final class BibleEngine: @unchecked Sendable {
    public static let shared = BibleEngine()
    
    private var db: OpaquePointer?
    private let lock = NSLock()
    private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    
    public private(set) var books: [BibleBook] = []
    
    // Canonical book aliases map covering all 66 books and common church abbreviations
    private let bookAliases: [String: String] = [
        "gen": "Genesis", "ge": "Genesis", "gn": "Genesis", "genesis": "Genesis",
        "exo": "Exodus", "ex": "Exodus", "exod": "Exodus", "exodus": "Exodus",
        "lev": "Leviticus", "le": "Leviticus", "lv": "Leviticus", "leviticus": "Leviticus",
        "num": "Numbers", "nu": "Numbers", "nm": "Numbers", "numbers": "Numbers",
        "deut": "Deuteronomy", "de": "Deuteronomy", "dt": "Deuteronomy", "deuteronomy": "Deuteronomy",
        "josh": "Joshua", "jos": "Joshua", "jsh": "Joshua", "joshua": "Joshua",
        "judg": "Judges", "jdg": "Judges", "jg": "Judges", "judges": "Judges",
        "ruth": "Ruth", "ru": "Ruth", "rth": "Ruth",
        "1sam": "1 Samuel", "1 sam": "1 Samuel", "1samuel": "1 Samuel", "1 samuel": "1 Samuel", "1s": "1 Samuel", "1sa": "1 Samuel", "i samuel": "1 Samuel",
        "2sam": "2 Samuel", "2 sam": "2 Samuel", "2samuel": "2 Samuel", "2 samuel": "2 Samuel", "2s": "2 Samuel", "2sa": "2 Samuel", "ii samuel": "2 Samuel",
        "1kgs": "1 Kings", "1 kgs": "1 Kings", "1kings": "1 Kings", "1 kings": "1 Kings", "1k": "1 Kings", "1ki": "1 Kings", "i kings": "1 Kings",
        "2kgs": "2 Kings", "2 kgs": "2 Kings", "2kings": "2 Kings", "2 kings": "2 Kings", "2k": "2 Kings", "2ki": "2 Kings", "ii kings": "2 Kings",
        "1chron": "1 Chronicles", "1 chron": "1 Chronicles", "1ch": "1 Chronicles", "1chr": "1 Chronicles", "1chronicles": "1 Chronicles", "1 chronicles": "1 Chronicles", "i chronicles": "1 Chronicles",
        "2chron": "2 Chronicles", "2 chron": "2 Chronicles", "2ch": "2 Chronicles", "2chr": "2 Chronicles", "2chronicles": "2 Chronicles", "2 chronicles": "2 Chronicles", "ii chronicles": "2 Chronicles",
        "ezra": "Ezra", "ezr": "Ezra",
        "neh": "Nehemiah", "ne": "Nehemiah", "nehemiah": "Nehemiah",
        "est": "Esther", "esth": "Esther", "esther": "Esther",
        "job": "Job", "jb": "Job",
        "ps": "Psalms", "psa": "Psalms", "psm": "Psalms", "psalm": "Psalms", "psalms": "Psalms",
        "prov": "Proverbs", "pro": "Proverbs", "prv": "Proverbs", "pr": "Proverbs", "proverbs": "Proverbs",
        "eccles": "Ecclesiastes", "ecc": "Ecclesiastes", "eccl": "Ecclesiastes", "ecclesiastes": "Ecclesiastes", "qoh": "Ecclesiastes",
        "song": "Song of Solomon", "songs": "Song of Solomon", "sos": "Song of Solomon", "canticles": "Song of Solomon", "song of songs": "Song of Solomon", "song of solomon": "Song of Solomon",
        "isa": "Isaiah", "is": "Isaiah", "isaiah": "Isaiah",
        "jer": "Jeremiah", "je": "Jeremiah", "jeremiah": "Jeremiah",
        "lam": "Lamentations", "la": "Lamentations", "lamentations": "Lamentations",
        "ezek": "Ezekiel", "eze": "Ezekiel", "ezk": "Ezekiel", "ezekiel": "Ezekiel",
        "dan": "Daniel", "da": "Daniel", "dn": "Daniel", "daniel": "Daniel",
        "hos": "Hosea", "ho": "Hosea", "hosea": "Hosea",
        "joel": "Joel", "joe": "Joel", "jl": "Joel",
        "amos": "Amos", "am": "Amos",
        "obad": "Obadiah", "ob": "Obadiah", "oba": "Obadiah", "obadiah": "Obadiah",
        "jonah": "Jonah", "jon": "Jonah", "jnh": "Jonah",
        "mic": "Micah", "mi": "Micah", "micah": "Micah",
        "nah": "Nahum", "na": "Nahum", "nahum": "Nahum",
        "hab": "Habakkuk", "habakkuk": "Habakkuk",
        "zeph": "Zephaniah", "zep": "Zephaniah", "zp": "Zephaniah", "zephaniah": "Zephaniah",
        "hag": "Haggai", "hg": "Haggai", "haggai": "Haggai",
        "zech": "Zechariah", "zec": "Zechariah", "zc": "Zechariah", "zechariah": "Zechariah",
        "mal": "Malachi", "ml": "Malachi", "malachi": "Malachi",
        
        // New Testament
        "matt": "Matthew", "mat": "Matthew", "mt": "Matthew", "matthew": "Matthew",
        "mark": "Mark", "mar": "Mark", "mk": "Mark", "mrk": "Mark",
        "luke": "Luke", "luk": "Luke", "lk": "Luke",
        "john": "John", "joh": "John", "jn": "John", "jhn": "John",
        "acts": "Acts", "act": "Acts", "ac": "Acts",
        "rom": "Romans", "ro": "Romans", "rm": "Romans", "romans": "Romans",
        "1cor": "1 Corinthians", "1 cor": "1 Corinthians", "1co": "1 Corinthians", "1corinthians": "1 Corinthians", "1 corinthians": "1 Corinthians", "i corinthians": "1 Corinthians",
        "2cor": "2 Corinthians", "2 cor": "2 Corinthians", "2co": "2 Corinthians", "2corinthians": "2 Corinthians", "2 corinthians": "2 Corinthians", "ii corinthians": "2 Corinthians",
        "gal": "Galatians", "ga": "Galatians", "galatians": "Galatians",
        "eph": "Ephesians", "ephes": "Ephesians", "ephesians": "Ephesians",
        "phil": "Philippians", "php": "Philippians", "pp": "Philippians", "philippians": "Philippians",
        "col": "Colossians", "coloss": "Colossians", "colossians": "Colossians",
        "1thess": "1 Thessalonians", "1 thess": "1 Thessalonians", "1th": "1 Thessalonians", "1 thessalonians": "1 Thessalonians", "i thessalonians": "1 Thessalonians",
        "2thess": "2 Thessalonians", "2 thess": "2 Thessalonians", "2th": "2 Thessalonians", "2 thessalonians": "2 Thessalonians", "ii thessalonians": "2 Thessalonians",
        "1tim": "1 Timothy", "1 tim": "1 Timothy", "1ti": "1 Timothy", "1 timothy": "1 Timothy", "i timothy": "1 Timothy",
        "2tim": "2 Timothy", "2 tim": "2 Timothy", "2ti": "2 Timothy", "2 timothy": "2 Timothy", "ii timothy": "2 Timothy",
        "tit": "Titus", "ti": "Titus", "titus": "Titus",
        "philem": "Philemon", "phm": "Philemon", "philemon": "Philemon",
        "heb": "Hebrews", "he": "Hebrews", "hebrews": "Hebrews",
        "james": "James", "jas": "James", "jm": "James",
        "1pet": "1 Peter", "1 pet": "1 Peter", "1pe": "1 Peter", "1 peter": "1 Peter", "i peter": "1 Peter",
        "2pet": "2 Peter", "2 pet": "2 Peter", "2pe": "2 Peter", "2 peter": "2 Peter", "ii peter": "2 Peter",
        "1jn": "1 John", "1 jn": "1 John", "1john": "1 John", "1 john": "1 John", "i john": "1 John",
        "2jn": "2 John", "2 jn": "2 John", "2john": "2 John", "2 john": "2 John", "ii john": "2 John",
        "3jn": "3 John", "3 jn": "3 John", "3john": "3 John", "3 john": "3 John", "iii john": "3 John",
        "jude": "Jude", "jud": "Jude", "jd": "Jude",
        "rev": "Revelation", "re": "Revelation", "revelation": "Revelation", "apoc": "Revelation", "apocalypse": "Revelation"
    ]
    
    // Core fallback verses in case database is initializing
    private let fallbackVerses: [ScriptureVerse] = [
        ScriptureVerse(book: "Genesis", chapter: 1, verse: 1, text: "In the beginning God created the heaven and the earth.", translation: .kjv),
        ScriptureVerse(book: "Genesis", chapter: 1, verse: 2, text: "And the earth was without form, and void; and darkness was upon the face of the deep. And the Spirit of God moved upon the face of the waters.", translation: .kjv),
        ScriptureVerse(book: "Genesis", chapter: 1, verse: 3, text: "And God said, Let there be light: and there was light.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 1, text: "The LORD is my shepherd; I shall not want.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 2, text: "He maketh me to lie down in green pastures: he leadeth me beside the still waters.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 3, text: "He restoreth my soul: he leadeth me in the paths of righteousness for his name's sake.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 4, text: "Yea, though I walk through the valley of the shadow of death, I will fear no evil: for thou art with me; thy rod and thy staff they comfort me.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 5, text: "Thou preparest a table before me in the presence of mine enemies: thou anointest my head with oil; my cup runneth over.", translation: .kjv),
        ScriptureVerse(book: "Psalms", chapter: 23, verse: 6, text: "Surely goodness and mercy shall follow me all the days of my life: and I will dwell in the house of the LORD for ever.", translation: .kjv),
        ScriptureVerse(book: "John", chapter: 3, verse: 16, text: "For God so loved the world, that he gave his only begotten Son, that whosoever believeth in him should not perish, but have everlasting life.", translation: .kjv),
        ScriptureVerse(book: "Romans", chapter: 8, verse: 28, text: "And we know that all things work together for good to them that love God, to them who are the called according to his purpose.", translation: .kjv)
    ]
    
    public init() {
        openDatabase()
        loadBooks()
    }
    
    deinit {
        if let db = db {
            sqlite3_close(db)
        }
    }
    
    private func locateDatabaseURL() -> URL? {
        // 1. App Bundle Resource
        if let bundleURL = Bundle.main.url(forResource: "bible", withExtension: "sqlite") {
            return bundleURL
        }
        
        // 2. Project resource (swift run). Checked before Application Support so an
        //    older copy there can't hide translations added to the project database.
        let localResource = URL(fileURLWithPath: "Sources/AetherCast/Resources/bible.sqlite")
        if FileManager.default.fileExists(atPath: localResource.path) {
            return localResource
        }
        
        // 3. Application Support Directory
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AetherCast/bible.sqlite")
        if FileManager.default.fileExists(atPath: appSupport.path) {
            return appSupport
        }
        
        // 4. Current Working Directory
        let currentDir = URL(fileURLWithPath: "bible.sqlite")
        if FileManager.default.fileExists(atPath: currentDir.path) {
            return currentDir
        }
        
        return nil
    }
    
    private func openDatabase() {
        guard let url = locateDatabaseURL() else {
            print("[BibleEngine] SQLite database not found, using fallback verses")
            return
        }
        
        var database: OpaquePointer?
        if sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK {
            self.db = database
            attachUserBibles()
            print("[BibleEngine] Successfully connected to Bible Database at \(url.path)")
        } else {
            print("[BibleEngine] Failed to open SQLite database at \(url.path)")
        }
    }
    
    /// Bibles the church added (Settings → Bibles) live in their own file, read alongside the
    /// bundled ones through one view.
    private func attachUserBibles() {
        guard let db else { return }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "ATTACH DATABASE ? AS user", -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, BibleLibrary.shared.databaseURL.path, -1, transient)
            sqlite3_step(stmt)
        }
        sqlite3_finalize(stmt)
        let hasUser = sqlite3_exec(db, "SELECT 1 FROM user.verses LIMIT 1", nil, nil, nil) == SQLITE_OK
        sqlite3_exec(db, "DROP VIEW IF EXISTS temp.all_verses", nil, nil, nil)
        sqlite3_exec(db, hasUser
            ? "CREATE TEMP VIEW all_verses AS SELECT * FROM main.verses UNION ALL SELECT * FROM user.verses"
            : "CREATE TEMP VIEW all_verses AS SELECT * FROM main.verses", nil, nil, nil)
    }

    func userBiblesChanged() {
        lock.lock()
        defer { lock.unlock() }
        if let db { sqlite3_exec(db, "DETACH DATABASE user", nil, nil, nil) }
        attachUserBibles()
    }

    // MARK: Online chapters

    /// Sent when an online chapter arrives, so the Bible page can show it.
    public static let chapterLoaded = Notification.Name("AetherCast.bibleChapterLoaded")
    private var onlineChapters: [String: [ScriptureVerse]] = [:]
    private var onlineLoading: Set<String> = []

    /// An online chapter if it's here; otherwise starts fetching it and returns nil.
    private func onlineChapter(book: String, chapter: Int, translation: BibleTranslation) -> [ScriptureVerse]? {
        let key = "\(translation.code)|\(book)|\(chapter)"
        lock.lock()
        if let cached = onlineChapters[key] { lock.unlock(); return cached }
        let alreadyLoading = !onlineLoading.insert(key).inserted
        lock.unlock()
        guard !alreadyLoading, let entry = BibleLibrary.shared.entry(code: translation.code), let remote = entry.remoteID,
              let number = books.first(where: { $0.name == book })?.id else { return nil }
        Task {
            let apiKey = await MainActor.run { OnlineBibles.shared.apiKey }
            let result = try? await OnlineBibles.chapter(bibleID: remote, book: number, chapter: chapter, key: apiKey)
            let verses = (result?.verses ?? []).map { ScriptureVerse(book: book, chapter: chapter, verse: $0.0, text: $0.1, translation: translation) }
            if let copyright = result?.copyright, entry.copyright != copyright {
                BibleLibrary.shared.setCopyright(copyright.trimmingCharacters(in: .whitespacesAndNewlines), code: translation.code)
            }
            self.lock.withLock {
                self.onlineLoading.remove(key)
                if result != nil { self.onlineChapters[key] = verses }
            }
            await MainActor.run { NotificationCenter.default.post(name: Self.chapterLoaded, object: nil) }
        }
        return nil
    }

    private func loadBooks() {
        guard let db = db else {
            self.books = defaultCanonicalBooks
            return
        }
        
        lock.lock()
        defer { lock.unlock() }
        
        var stmt: OpaquePointer?
        let sql = "SELECT id, name, testament, total_chapters FROM books ORDER BY id ASC"
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            var loaded: [BibleBook] = []
            while sqlite3_step(stmt) == SQLITE_ROW {
                let id = Int(sqlite3_column_int(stmt, 0))
                let name = String(cString: sqlite3_column_text(stmt, 1))
                let testament = String(cString: sqlite3_column_text(stmt, 2))
                let totalChapters = Int(sqlite3_column_int(stmt, 3))
                loaded.append(BibleBook(id: id, name: name, testament: testament, totalChapters: totalChapters))
            }
            sqlite3_finalize(stmt)
            if !loaded.isEmpty {
                self.books = loaded
                return
            }
        }
        self.books = defaultCanonicalBooks
    }
    
    // Natural reference parser: parses "John 3:16", "Jn 3:16-18", "Psalm 23", "Rom 8:28", "1 Cor 13:4-7", "Genesis 1:1"
    public func parseReference(_ input: String, translation: BibleTranslation = .kjv) -> ScriptureQuery? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        
        // Regex pattern supporting 1-3 word book titles with chapter and optional verse/range (separated by : or space)
        let pattern = #"^([0-9]?\s*[A-Za-z]+(?:\s+[A-Za-z]+)*)\s+([0-9]+)(?:[:\s]([0-9]+)(?:-([0-9]+))?)?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return fallbackParse(trimmed, translation: translation) }
        let nsString = trimmed as NSString
        let results = regex.matches(in: trimmed, range: NSRange(location: 0, length: nsString.length))
        
        guard let match = results.first else {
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
        
        let canonicalBook = resolveCanonicalBook(bookRaw)
        return ScriptureQuery(book: canonicalBook, chapter: chapter, startVerse: startVerse, endVerse: endVerse, translation: translation)
    }
    
    private func fallbackParse(_ input: String, translation: BibleTranslation) -> ScriptureQuery? {
        let parts = input.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
        if parts.count >= 2, let chapter = Int(parts.last!) {
            let bookPart = parts.dropLast().joined(separator: " ").lowercased()
            let canonicalBook = resolveCanonicalBook(bookPart)
            return ScriptureQuery(book: canonicalBook, chapter: chapter, startVerse: 1, endVerse: 999, translation: translation)
        }
        return nil
    }
    
    public func resolveCanonicalBook(_ rawInput: String) -> String {
        let cleaned = rawInput.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cleaned.isEmpty { return "" }
        
        // 1. Direct alias match (e.g. "gen" -> "Genesis", "ex" -> "Exodus")
        if let canonical = bookAliases[cleaned] {
            return canonical
        }
        
        // 2. Stripped whitespace alias match (e.g. "1 sam" vs "1sam")
        let stripped = cleaned.replacingOccurrences(of: " ", with: "")
        if let canonical = bookAliases[stripped] {
            return canonical
        }
        
        // 3. Exact full book name match
        if let matched = books.first(where: { $0.name.lowercased() == cleaned }) {
            return matched.name
        }
        
        // 4. Exact full book name with spaces stripped
        if let matched = books.first(where: { $0.name.lowercased().replacingOccurrences(of: " ", with: "") == stripped }) {
            return matched.name
        }
        
        // 5. Prefix match against full canonical book names (e.g. "gene" -> "Genesis", "matth" -> "Matthew")
        if let matched = books.first(where: { $0.name.lowercased().hasPrefix(cleaned) }) {
            return matched.name
        }
        
        // 6. Prefix match with spaces stripped on full book names (e.g. "1corin" -> "1 Corinthians")
        if let matched = books.first(where: { $0.name.lowercased().replacingOccurrences(of: " ", with: "").hasPrefix(stripped) }) {
            return matched.name
        }
        
        // 7. Check if any alias starts with cleaned prefix (e.g. "ge" -> "gen" -> "Genesis")
        let aliasCandidates = bookAliases.filter { $0.key.hasPrefix(cleaned) || $0.key.hasPrefix(stripped) }
        if let bestAlias = aliasCandidates.sorted(by: { $0.key.count < $1.key.count }).first {
            return bestAlias.value
        }
        
        return rawInput.capitalized
    }
    
    public func canonicalBookOrNil(_ rawInput: String) -> String? {
        let resolved = resolveCanonicalBook(rawInput)
        if books.contains(where: { $0.name.caseInsensitiveCompare(resolved) == .orderedSame }) {
            return resolved
        }
        return nil
    }
    
    public func isCanonicalBook(_ name: String) -> Bool {
        return canonicalBookOrNil(name) != nil
    }
    
    public func fetchVerses(query: ScriptureQuery) -> [ScriptureVerse] {
        if query.translation.isOnline {
            return (onlineChapter(book: query.book, chapter: query.chapter, translation: query.translation) ?? [])
                .filter { $0.verse >= query.startVerse && $0.verse <= query.endVerse }
        }
        guard let db = db else {
            return fallbackFetch(query: query)
        }
        
        lock.lock()
        defer { lock.unlock() }
        
        var results: [ScriptureVerse] = []
        var stmt: OpaquePointer?
        
        let sql = """
        SELECT b.name, v.chapter, v.verse, v.text, v.translation
        FROM all_verses v
        JOIN books b ON v.book_id = b.id
        WHERE v.translation = ? AND LOWER(b.name) = LOWER(?) AND v.chapter = ? AND v.verse >= ? AND v.verse <= ?
        ORDER BY v.verse ASC
        """
        
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            let translationCode = query.translation.code
            sqlite3_bind_text(stmt, 1, translationCode, -1, SQLITE_TRANSIENT)
            sqlite3_bind_text(stmt, 2, query.book, -1, SQLITE_TRANSIENT)
            sqlite3_bind_int(stmt, 3, Int32(query.chapter))
            sqlite3_bind_int(stmt, 4, Int32(query.startVerse))
            sqlite3_bind_int(stmt, 5, Int32(query.endVerse))
            
            while sqlite3_step(stmt) == SQLITE_ROW {
                let bookName = String(cString: sqlite3_column_text(stmt, 0))
                let chapter = Int(sqlite3_column_int(stmt, 1))
                let verse = Int(sqlite3_column_int(stmt, 2))
                let text = String(cString: sqlite3_column_text(stmt, 3))
                let transCode = String(cString: sqlite3_column_text(stmt, 4))
                let trans = BibleTranslation.allCases.first(where: { $0.code == transCode }) ?? query.translation
                
                results.append(ScriptureVerse(book: bookName, chapter: chapter, verse: verse, text: text, translation: trans))
            }
            sqlite3_finalize(stmt)
        } else {
            print("[BibleEngine] Fetch prepare failed: \(String(cString: sqlite3_errmsg(db)))")
        }
        
        if results.isEmpty {
            return fallbackFetch(query: query)
        }
        return results
    }
    
    /// Every verse of a translation, in order: (book, chapter, verse, text). Used to recognise quotes.
    public func allVerses(translation: BibleTranslation) -> [(book: String, chapter: Int, verse: Int, text: String)] {
        guard let db else { return [] }
        lock.lock()
        defer { lock.unlock() }
        var rows: [(book: String, chapter: Int, verse: Int, text: String)] = []
        rows.reserveCapacity(31_200)
        var stmt: OpaquePointer?
        let sql = "SELECT b.name, v.chapter, v.verse, v.text FROM all_verses v JOIN books b ON v.book_id = b.id WHERE v.translation = ? ORDER BY v.id"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return [] }
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, translation.code, -1, SQLITE_TRANSIENT)
        while sqlite3_step(stmt) == SQLITE_ROW {
            rows.append((String(cString: sqlite3_column_text(stmt, 0)), Int(sqlite3_column_int(stmt, 1)),
                         Int(sqlite3_column_int(stmt, 2)), String(cString: sqlite3_column_text(stmt, 3))))
        }
        return rows
    }

    /// How many verses a chapter has (0 if it doesn't exist).
    public func verseCount(book: String, chapter: Int, translation: BibleTranslation = .kjv) -> Int {
        getVersesForChapter(book: book, chapter: chapter, translation: translation).last?.verse ?? 0
    }

    public func searchScriptures(text: String, translation: BibleTranslation = .kjv, limit: Int = 40) -> [ScriptureVerse] {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return [] }
        
        let words = q.components(separatedBy: .whitespaces)
            .map { $0.replacingOccurrences(of: "[%_]", with: "", options: .regularExpression)
                .trimmingCharacters(in: CharacterSet(charactersIn: ",.;:?!\"“”")) }
            .filter { !$0.isEmpty }
        guard !words.isEmpty else { return [] }
        
        guard let db = db else {
            return fallbackVerses.filter { verse in
                words.allSatisfy { w in verse.text.localizedCaseInsensitiveContains(w) }
            }
        }
        
        lock.lock()
        defer { lock.unlock() }
        
        var results: [ScriptureVerse] = []
        var stmt: OpaquePointer?
        
        let conditions = words.map { _ in "REPLACE(REPLACE(v.text, '’', ''''), '‘', '''') LIKE ?" }.joined(separator: " AND ")
        let sql = """
        SELECT b.name, v.chapter, v.verse, v.text, v.translation
        FROM all_verses v
        JOIN books b ON v.book_id = b.id
        WHERE v.translation = ? AND \(conditions)
        ORDER BY b.id ASC, v.chapter ASC, v.verse ASC
        LIMIT ?
        """
        
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            sqlite3_bind_text(stmt, 1, translation.code, -1, SQLITE_TRANSIENT)
            for (idx, word) in words.enumerated() {
                // Some translations print ’ and some ', so either finds both.
                let pattern = "%" + word.replacingOccurrences(of: "[’‘]", with: "'", options: .regularExpression) + "%"
                sqlite3_bind_text(stmt, Int32(2 + idx), pattern, -1, SQLITE_TRANSIENT)
            }
            sqlite3_bind_int(stmt, Int32(2 + words.count), Int32(limit))
            
            while sqlite3_step(stmt) == SQLITE_ROW {
                let bookName = String(cString: sqlite3_column_text(stmt, 0))
                let chapter = Int(sqlite3_column_int(stmt, 1))
                let verse = Int(sqlite3_column_int(stmt, 2))
                let text = String(cString: sqlite3_column_text(stmt, 3))
                let transCode = String(cString: sqlite3_column_text(stmt, 4))
                let trans = BibleTranslation.allCases.first(where: { $0.code == transCode }) ?? translation
                
                results.append(ScriptureVerse(book: bookName, chapter: chapter, verse: verse, text: text, translation: trans))
            }
            sqlite3_finalize(stmt)
        }
        return results
    }
    
    public func getVersesForChapter(book: String, chapter: Int, translation: BibleTranslation = .kjv) -> [ScriptureVerse] {
        let query = ScriptureQuery(book: book, chapter: chapter, startVerse: 1, endVerse: 999, translation: translation)
        return fetchVerses(query: query)
    }
    
    private func fallbackFetch(query: ScriptureQuery) -> [ScriptureVerse] {
        fallbackVerses.filter { v in
            v.book.caseInsensitiveCompare(query.book) == .orderedSame &&
            v.chapter == query.chapter &&
            v.verse >= query.startVerse &&
            v.verse <= query.endVerse &&
            v.translation == query.translation
        }.sorted { $0.verse < $1.verse }
    }
    
    private var defaultCanonicalBooks: [BibleBook] {
        let names = [
            "Genesis", "Exodus", "Leviticus", "Numbers", "Deuteronomy",
            "Joshua", "Judges", "Ruth", "1 Samuel", "2 Samuel",
            "1 Kings", "2 Kings", "1 Chronicles", "2 Chronicles", "Ezra",
            "Nehemiah", "Esther", "Job", "Psalms", "Proverbs",
            "Ecclesiastes", "Song of Solomon", "Isaiah", "Jeremiah", "Lamentations",
            "Ezekiel", "Daniel", "Hosea", "Joel", "Amos",
            "Obadiah", "Jonah", "Micah", "Nahum", "Habakkuk",
            "Zephaniah", "Haggai", "Zechariah", "Malachi",
            "Matthew", "Mark", "Luke", "John", "Acts",
            "Romans", "1 Corinthians", "2 Corinthians", "Galatians", "Ephesians",
            "Philippians", "Colossians", "1 Thessalonians", "2 Thessalonians", "1 Timothy",
            "2 Timothy", "Titus", "Philemon", "Hebrews", "James",
            "1 Peter", "2 Peter", "1 John", "2 John", "3 John",
            "Jude", "Revelation"
        ]
        return names.enumerated().map { idx, name in
            BibleBook(id: idx + 1, name: name, testament: idx < 39 ? "OT" : "NT", totalChapters: 50)
        }
    }
}
