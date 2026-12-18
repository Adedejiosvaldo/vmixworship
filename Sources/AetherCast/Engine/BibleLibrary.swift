import Foundation
import SQLite3
import AppKit

/// Bibles the church adds: imported from files it owns (Zefania XML, OSIS), or read online
/// from API.Bible with its own key. Imported text is kept in `bibles.sqlite` in the app's folder,
/// laid out like the bundled database; online text stays in memory only.
public final class BibleLibrary: @unchecked Sendable {
    public static let shared = BibleLibrary()

    public struct Installed: Codable, Hashable, Sendable {
        public var code: String
        public var name: String
        /// "file" or "online".
        public var kind: String
        /// API.Bible's id for online translations.
        public var remoteID: String?
        public var copyright: String?
    }

    private let lock = NSLock()
    private var installed: [Installed] = []
    public let databaseURL: URL

    init(databaseURL: URL = AppStorageLocation.directory.appendingPathComponent("bibles.sqlite")) {
        self.databaseURL = databaseURL
        createIfNeeded()
        reload()
    }

    public var translations: [Installed] { lock.withLock { installed } }

    func entry(code: String) -> Installed? { lock.withLock { installed.first { $0.code == code } } }

    // MARK: Database

    private func open() -> OpaquePointer? {
        var db: OpaquePointer?
        guard sqlite3_open_v2(databaseURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(db)
            return nil
        }
        return db
    }

    private func createIfNeeded() {
        guard let db = open() else { return }
        defer { sqlite3_close(db) }
        sqlite3_exec(db, """
            CREATE TABLE IF NOT EXISTS verses (id INTEGER PRIMARY KEY, translation TEXT NOT NULL, book_id INTEGER NOT NULL,
                chapter INTEGER NOT NULL, verse INTEGER NOT NULL, text TEXT NOT NULL);
            CREATE INDEX IF NOT EXISTS idx_user_verses ON verses(translation, book_id, chapter, verse);
            CREATE TABLE IF NOT EXISTS translations (code TEXT PRIMARY KEY, name TEXT NOT NULL, kind TEXT NOT NULL,
                remote_id TEXT, copyright TEXT);
            """, nil, nil, nil)
    }

    func reload() {
        guard let db = open() else { return }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        var list: [Installed] = []
        if sqlite3_prepare_v2(db, "SELECT code, name, kind, remote_id, copyright FROM translations ORDER BY name", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                func text(_ i: Int32) -> String? { sqlite3_column_text(stmt, i).map { String(cString: $0) } }
                list.append(Installed(code: text(0) ?? "", name: text(1) ?? "", kind: text(2) ?? "file", remoteID: text(3), copyright: text(4)))
            }
        }
        sqlite3_finalize(stmt)
        lock.withLock { installed = list }
    }

    /// Stores a translation's verses (book number 1-66, chapter, verse, text), replacing any with the same code.
    func store(_ entry: Installed, verses: [(book: Int, chapter: Int, verse: Int, text: String)]) throws {
        guard let db = open() else { throw ImportFailure.cantSave }
        defer { sqlite3_close(db) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_exec(db, "BEGIN", nil, nil, nil)
        var stmt: OpaquePointer?
        sqlite3_prepare_v2(db, "DELETE FROM verses WHERE translation = ?", -1, &stmt, nil)
        sqlite3_bind_text(stmt, 1, entry.code, -1, transient)
        sqlite3_step(stmt); sqlite3_finalize(stmt)
        sqlite3_prepare_v2(db, "INSERT INTO verses (translation, book_id, chapter, verse, text) VALUES (?, ?, ?, ?, ?)", -1, &stmt, nil)
        for v in verses {
            sqlite3_reset(stmt)
            sqlite3_bind_text(stmt, 1, entry.code, -1, transient)
            sqlite3_bind_int(stmt, 2, Int32(v.book))
            sqlite3_bind_int(stmt, 3, Int32(v.chapter))
            sqlite3_bind_int(stmt, 4, Int32(v.verse))
            sqlite3_bind_text(stmt, 5, v.text, -1, transient)
            guard sqlite3_step(stmt) == SQLITE_DONE else {
                sqlite3_finalize(stmt); sqlite3_exec(db, "ROLLBACK", nil, nil, nil); throw ImportFailure.cantSave
            }
        }
        sqlite3_finalize(stmt)
        sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO translations (code, name, kind, remote_id, copyright) VALUES (?, ?, ?, ?, ?)", -1, &stmt, nil)
        sqlite3_bind_text(stmt, 1, entry.code, -1, transient)
        sqlite3_bind_text(stmt, 2, entry.name, -1, transient)
        sqlite3_bind_text(stmt, 3, entry.kind, -1, transient)
        if let id = entry.remoteID { sqlite3_bind_text(stmt, 4, id, -1, transient) } else { sqlite3_bind_null(stmt, 4) }
        if let c = entry.copyright { sqlite3_bind_text(stmt, 5, c, -1, transient) } else { sqlite3_bind_null(stmt, 5) }
        sqlite3_step(stmt); sqlite3_finalize(stmt)
        sqlite3_exec(db, "COMMIT", nil, nil, nil)
        reload()
        BibleEngine.shared.userBiblesChanged()
    }

    /// Saves the copyright line an online Bible sends with its text.
    func setCopyright(_ copyright: String, code: String) {
        guard let db = open() else { return }
        defer { sqlite3_close(db) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        var stmt: OpaquePointer?
        sqlite3_prepare_v2(db, "UPDATE translations SET copyright = ? WHERE code = ?", -1, &stmt, nil)
        sqlite3_bind_text(stmt, 1, copyright, -1, transient)
        sqlite3_bind_text(stmt, 2, code, -1, transient)
        sqlite3_step(stmt); sqlite3_finalize(stmt)
        reload()
    }

    public func remove(code: String) {
        guard let db = open() else { return }
        defer { sqlite3_close(db) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for sql in ["DELETE FROM verses WHERE translation = ?", "DELETE FROM translations WHERE code = ?"] {
            var stmt: OpaquePointer?
            sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
            sqlite3_bind_text(stmt, 1, code, -1, transient)
            sqlite3_step(stmt); sqlite3_finalize(stmt)
        }
        reload()
        BibleEngine.shared.userBiblesChanged()
    }

    // MARK: Importing files

    public enum ImportFailure: LocalizedError {
        case unreadable, empty, cantSave, codeTaken(String)
        public var errorDescription: String? {
            switch self {
            case .unreadable: return "That file isn't a Bible AetherCast can read. Use Zefania XML or OSIS."
            case .empty: return "No verses were found in that file."
            case .cantSave: return "The Bible couldn't be saved."
            case .codeTaken(let code): return "\(code) is one of AetherCast's own translations. Give it another short name."
            }
        }
    }

    /// Reads a Zefania or OSIS file and adds it under `code`.
    public func importFile(_ url: URL, code: String, name: String) throws -> Int {
        let code = code.trimmingCharacters(in: .whitespaces).uppercased()
        guard !BibleTranslation.builtIn.contains(where: { $0.code == code }) else { throw ImportFailure.codeTaken(code) }
        let data = try Data(contentsOf: url)
        let verses = BibleFileReader.verses(from: data)
        guard !verses.isEmpty else { throw ImportFailure.empty }
        try store(Installed(code: code, name: name, kind: "file"), verses: verses)
        return verses.count
    }

    @MainActor
    public func importWithPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.xml]
        panel.message = "Choose a Bible in Zefania XML or OSIS format that your church owns or is licensed to use"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let alert = NSAlert()
        alert.messageText = "Name this translation"
        alert.informativeText = "A short code (like NIV) and its full name."
        let code = NSTextField(frame: NSRect(x: 0, y: 30, width: 260, height: 24))
        code.placeholderString = "Short code, e.g. NIV"
        let full = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        full.placeholderString = "Full name"
        full.stringValue = url.deletingPathExtension().lastPathComponent
        let stack = NSView(frame: NSRect(x: 0, y: 0, width: 260, height: 54))
        stack.addSubview(code); stack.addSubview(full)
        alert.accessoryView = stack
        alert.addButton(withTitle: "Import")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn, !code.stringValue.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        do {
            let count = try importFile(url, code: code.stringValue, name: full.stringValue.isEmpty ? code.stringValue : full.stringValue)
            AppState.shared.showNotice(OperatorNotice(message: "Added \(code.stringValue.uppercased()): \(count) verses."))
        } catch {
            AppState.shared.showNotice(OperatorNotice(message: error.localizedDescription))
        }
    }
}

// MARK: - Zefania and OSIS

enum BibleFileReader {
    /// OSIS book names, in canonical order (1-66).
    static let osisBooks = ["Gen", "Exod", "Lev", "Num", "Deut", "Josh", "Judg", "Ruth", "1Sam", "2Sam", "1Kgs", "2Kgs",
        "1Chr", "2Chr", "Ezra", "Neh", "Esth", "Job", "Ps", "Prov", "Eccl", "Song", "Isa", "Jer", "Lam", "Ezek", "Dan",
        "Hos", "Joel", "Amos", "Obad", "Jonah", "Mic", "Nah", "Hab", "Zeph", "Hag", "Zech", "Mal", "Matt", "Mark", "Luke",
        "John", "Acts", "Rom", "1Cor", "2Cor", "Gal", "Eph", "Phil", "Col", "1Thess", "2Thess", "1Tim", "2Tim", "Titus",
        "Phlm", "Heb", "Jas", "1Pet", "2Pet", "1John", "2John", "3John", "Jude", "Rev"]

    static func verses(from data: Data) -> [(book: Int, chapter: Int, verse: Int, text: String)] {
        let reader = Reader()
        let parser = XMLParser(data: data)
        parser.delegate = reader
        parser.parse()
        return reader.verses
    }

    /// Zefania: <BIBLEBOOK bnumber="43"><CHAPTER cnumber="3"><VERS vnumber="16">text</VERS>.
    /// OSIS: <verse osisID="John.3.16">text</verse>, or milestones <verse sID="John.3.16"/>text<verse eID="John.3.16"/>.
    final class Reader: NSObject, XMLParserDelegate {
        var verses: [(book: Int, chapter: Int, verse: Int, text: String)] = []
        private var book = 0, chapter = 0
        private var current: (book: Int, chapter: Int, verse: Int)?
        private var text = ""
        /// Footnotes and headings aren't verse text.
        private var skipping = 0

        private func finish() {
            if let c = current {
                let cleaned = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
                if !cleaned.isEmpty { verses.append((c.book, c.chapter, c.verse, cleaned)) }
            }
            current = nil
            text = ""
        }

        static func osisID(_ id: String) -> (Int, Int, Int)? {
            let parts = id.split(separator: ".")
            guard parts.count >= 3, let b = BibleFileReader.osisBooks.firstIndex(of: String(parts[0])),
                  let c = Int(parts[1]), let v = Int(parts[2]) else { return nil }
            return (b + 1, c, v)
        }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
            switch name.lowercased() {
            case "biblebook": book = Int(attributes["bnumber"] ?? "") ?? 0
            case "chapter":
                if let n = Int(attributes["cnumber"] ?? "") { chapter = n }
            case "vers":
                finish()
                if let v = Int(attributes["vnumber"] ?? ""), book > 0 { current = (book, chapter, v) }
            case "verse":
                if let id = attributes["osisID"] ?? attributes["sID"], let ref = Self.osisID(id) {
                    finish()
                    current = (ref.0, ref.1, ref.2)
                } else if attributes["eID"] != nil {
                    finish()
                }
            case "note", "title", "rf", "fn", "dl", "reference" where current == nil, "caption":
                skipping += 1
            default: break
            }
        }

        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name.lowercased() {
            case "vers": finish()
            case "verse" where current != nil && !text.isEmpty: finish() // containment form
            case "note", "title", "rf", "fn", "dl", "caption": skipping = max(0, skipping - 1)
            default: break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if current != nil, skipping == 0 { text += string }
        }
    }
}

// MARK: - API.Bible

/// Online translations from API.Bible, with the church's own key. Chapters are fetched when
/// they're opened and kept in memory only. Which Bibles a key can read depends on its licences.
@MainActor
public final class OnlineBibles: ObservableObject {
    public static let shared = OnlineBibles()

    public struct Available: Identifiable, Hashable, Sendable {
        public let id: String
        public let abbreviation: String
        public let name: String
        public let language: String
    }

    @Published public var apiKey: String { didSet { UserDefaults.standard.set(apiKey, forKey: "apiBible.key") } }
    @Published public private(set) var available: [Available] = []
    @Published public private(set) var problem: String?
    @Published public private(set) var isBusy = false

    nonisolated static let base = URL(string: "https://rest.api.bible/v1/")!
    nonisolated(unsafe) static var fetch: @Sendable (URLRequest) async throws -> (Data, URLResponse) = { try await URLSession.shared.data(for: $0) }

    /// USFM book ids, in canonical order.
    nonisolated static let usfmBooks = ["GEN", "EXO", "LEV", "NUM", "DEU", "JOS", "JDG", "RUT", "1SA", "2SA", "1KI", "2KI",
        "1CH", "2CH", "EZR", "NEH", "EST", "JOB", "PSA", "PRO", "ECC", "SNG", "ISA", "JER", "LAM", "EZK", "DAN", "HOS",
        "JOL", "AMO", "OBA", "JON", "MIC", "NAM", "HAB", "ZEP", "HAG", "ZEC", "MAL", "MAT", "MRK", "LUK", "JHN", "ACT",
        "ROM", "1CO", "2CO", "GAL", "EPH", "PHP", "COL", "1TH", "2TH", "1TI", "2TI", "TIT", "PHM", "HEB", "JAS", "1PE",
        "2PE", "1JN", "2JN", "3JN", "JUD", "REV"]

    init() { apiKey = UserDefaults.standard.string(forKey: "apiBible.key") ?? "" }

    nonisolated static func request(_ path: String, key: String) -> URLRequest {
        var request = URLRequest(url: URL(string: path, relativeTo: base)!)
        request.setValue(key, forHTTPHeaderField: "api-key")
        request.timeoutInterval = 15
        return request
    }

    nonisolated static func json(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await fetch(request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch status {
        case 200: break
        case 401, 403: throw Failure("API.Bible didn't accept the key, or it isn't licensed for this Bible.")
        case 404: throw Failure("API.Bible doesn't have that passage in this Bible.")
        case 429: throw Failure("API.Bible's limit for this key was reached. Try again later.")
        default: throw Failure("API.Bible answered with an error (\(status)).")
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw Failure("API.Bible sent something unexpected.") }
        return json
    }

    struct Failure: LocalizedError { let text: String; init(_ text: String) { self.text = text }; var errorDescription: String? { text } }

    /// The Bibles this key can read.
    public func loadAvailable() {
        isBusy = true
        problem = nil
        let key = apiKey.trimmingCharacters(in: .whitespaces)
        Task {
            do {
                let json = try await Self.json(Self.request("bibles", key: key))
                available = ((json["data"] as? [[String: Any]]) ?? []).map {
                    Available(id: $0["id"] as? String ?? "", abbreviation: ($0["abbreviationLocal"] as? String) ?? ($0["abbreviation"] as? String) ?? "?",
                              name: ($0["nameLocal"] as? String) ?? ($0["name"] as? String) ?? "Bible",
                              language: (($0["language"] as? [String: Any])?["name"] as? String) ?? "")
                }.sorted { ($0.language, $0.name) < ($1.language, $1.name) }
            } catch {
                problem = error.localizedDescription
            }
            isBusy = false
        }
    }

    /// Adds an online Bible to the translation menu (no text is saved).
    public func add(_ bible: Available) {
        let code = bible.abbreviation.uppercased()
        guard !BibleTranslation.builtIn.contains(where: { $0.code == code }) else {
            problem = "\(code) is already one of AetherCast's own translations."
            return
        }
        try? BibleLibrary.shared.store(.init(code: code, name: bible.name, kind: "online", remoteID: bible.id), verses: [])
    }

    /// A chapter, as verses. Verse numbers come back in brackets: "[16] For God so loved…".
    nonisolated static func chapter(bibleID: String, book: Int, chapter: Int, key: String) async throws -> (verses: [(Int, String)], copyright: String?) {
        guard (1...66).contains(book) else { return ([], nil) }
        let path = "bibles/\(bibleID)/chapters/\(usfmBooks[book - 1]).\(chapter)?content-type=text&include-notes=false&include-titles=false&include-chapter-numbers=false&include-verse-numbers=true&include-verse-spans=false"
        let json = try await json(request(path, key: key))
        let data = json["data"] as? [String: Any] ?? [:]
        return (parse(data["content"] as? String ?? ""), data["copyright"] as? String)
    }

    nonisolated static func parse(_ content: String) -> [(Int, String)] {
        var result: [(Int, String)] = []
        let pattern = try! NSRegularExpression(pattern: #"\[(\d+)\]"#)
        let ns = content as NSString
        let matches = pattern.matches(in: content, range: NSRange(location: 0, length: ns.length))
        for (i, match) in matches.enumerated() {
            let number = Int(ns.substring(with: match.range(at: 1))) ?? 0
            let start = match.range.location + match.range.length
            let end = i + 1 < matches.count ? matches[i + 1].range.location : ns.length
            let text = ns.substring(with: NSRange(location: start, length: end - start))
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if number > 0, !text.isEmpty { result.append((number, text)) }
        }
        return result
    }
}
