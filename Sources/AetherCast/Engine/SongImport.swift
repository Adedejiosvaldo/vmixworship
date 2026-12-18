import Foundation
import AppKit
import SQLite3
import UniformTypeIdentifiers

/// Reads songs from other worship software: OpenLyrics (OpenLP, and the export format of
/// several others), CCLI SongSelect (.usr and the plain-text download), EasyWorship 6/7
/// libraries, and plain text with "Verse 1" / "Chorus" headings.
public enum SongImport {
    public enum Failure: LocalizedError {
        case unreadable(String)
        case empty(String)
        public var errorDescription: String? {
            switch self {
            case .unreadable(let name): return "\(name) isn't a song file AetherCast can read."
            case .empty(let name): return "\(name) has no songs in it."
            }
        }
    }

    /// The songs in a file (or an EasyWorship library folder).
    public static func songs(from url: URL) throws -> [Song] {
        let name = url.lastPathComponent
        if url.hasDirectoryPath || url.pathExtension.lowercased() == "db" {
            let songs = try EasyWorshipLibrary.songs(at: url)
            guard !songs.isEmpty else { throw Failure.empty(name) }
            return songs
        }
        let data = try Data(contentsOf: url)
        guard let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
                ?? String(data: data, encoding: .windowsCP1252) else { throw Failure.unreadable(name) }
        let song: Song?
        switch url.pathExtension.lowercased() {
        case "xml": song = OpenLyrics.song(from: data)
        case "usr": song = SongSelect.songFromUSR(text)
        default:
            if text.contains("<song") && text.contains("<lyrics") { song = OpenLyrics.song(from: data) }
            else if text.contains("[File]") && text.contains("Words=") { song = SongSelect.songFromUSR(text) }
            else { song = SongSelect.songFromText(text, fallbackTitle: url.deletingPathExtension().lastPathComponent) }
        }
        guard let song, !song.sections.isEmpty else { throw Failure.unreadable(name) }
        return [song]
    }

    /// Adds songs to the library; ones already there (same title and author) aren't doubled.
    @MainActor
    public static func add(_ songs: [Song], to store: SongStore = .shared) -> (added: Int, existing: Int) {
        var added = 0, existing = 0
        for song in songs {
            if store.match(song) != nil { existing += 1 } else { _ = store.save(song); added += 1 }
        }
        return (added, existing)
    }

    /// Asks for files, imports them and says what happened.
    @MainActor
    public static func importWithPanel() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.message = "Choose song files (OpenLyrics .xml, SongSelect .usr or .txt, plain text), or an EasyWorship Songs.db"
        panel.prompt = "Import"
        guard panel.runModal() == .OK else { return }
        var songs: [Song] = [], problems: [String] = []
        for url in panel.urls {
            do { songs += try Self.songs(from: url) } catch { problems.append(error.localizedDescription) }
        }
        let result = add(songs)
        var message = "Added \(result.added) song\(result.added == 1 ? "" : "s")."
        if result.existing > 0 { message += " \(result.existing) were already in the library." }
        if !problems.isEmpty { message += " " + problems.prefix(3).joined(separator: " ") }
        AppState.shared.showNotice(OperatorNotice(message: message))
    }

    // MARK: Section headings

    /// "Verse 2", "V2", "Chorus", "Pre-Chorus 1", "Refrain", "Ending" → a section type and number.
    static func heading(_ line: String) -> (SongSectionType, Int)? {
        let text = line.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "[]():"))
        guard !text.isEmpty, text.count <= 20 else { return nil }
        let pattern = #"^(?i)(verse|v|chorus|c|refrain|pre[- ]?chorus|pc|bridge|b|tag|intro|outro|ending|coda)\s*(\d*)$"#
        guard let match = text.range(of: pattern, options: .regularExpression) else { return nil }
        let word = text[match].lowercased().trimmingCharacters(in: .decimalDigits).trimmingCharacters(in: .whitespaces)
        let number = Int(text.filter(\.isNumber)) ?? 1
        let type: SongSectionType
        switch word {
        case "verse", "v": type = .verse
        case "chorus", "c", "refrain": type = .chorus
        case "pre-chorus", "pre chorus", "prechorus", "pc": type = .preChorus
        case "bridge", "b": type = .bridge
        case "tag", "coda": type = .tag
        case "intro": type = .intro
        default: type = .outro
        }
        return (type, number)
    }

    /// Splits lyrics into sections: a heading line starts one; otherwise blank lines do,
    /// numbered as verses.
    static func sections(fromLyrics text: String) -> [SongSection] {
        var sections: [SongSection] = []
        var current: (SongSectionType, Int)?
        var lines: [String] = []
        var verseNumber = 0
        func flush() {
            let body = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            lines.removeAll()
            guard !body.isEmpty else { return }
            let kind: (SongSectionType, Int)
            if let current { kind = current } else { verseNumber += 1; kind = (.verse, verseNumber) }
            sections.append(SongSection(type: kind.0, number: kind.1, lyrics: body))
        }
        for raw in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if let heading = heading(line) {
                flush()
                current = heading
                if heading.0 == .verse { verseNumber = heading.1 }
            } else if line.isEmpty {
                flush()
                current = nil
            } else {
                lines.append(line)
            }
        }
        flush()
        return sections
    }
}

// MARK: - OpenLyrics

enum OpenLyrics {
    static func song(from data: Data) -> Song? {
        guard let doc = try? XMLDocument(data: data) else { return nil }
        func values(_ path: String) -> [String] {
            ((try? doc.nodes(forXPath: path)) ?? []).compactMap { $0.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines) }
        }
        guard let title = values("//*[local-name()='title']").first, !title.isEmpty else { return nil }
        let authors = values("//*[local-name()='author']")
        let ccli = values("//*[local-name()='ccliNo']").first ?? ""
        let verses = (try? doc.nodes(forXPath: "//*[local-name()='verse']")) ?? []
        // Verses in order; a verse given in two languages (lang="en", lang="yo") becomes one
        // two-language slide.
        var order: [String] = []
        var texts: [String: [String]] = [:]
        for case let verse as XMLElement in verses {
            let name = verse.attribute(forName: "name")?.stringValue ?? "v1"
            let lines = (try? verse.nodes(forXPath: ".//*[local-name()='lines']")) ?? []
            let text = lines.map { node -> String in
                // <br/> is a line break; chords and comments aren't lyrics.
                guard let element = node as? XMLElement else { return node.stringValue ?? "" }
                return element.children?.map { child -> String in
                    if child.kind == .text { return child.stringValue ?? "" }
                    switch child.localName {
                    case "br": return "\n"
                    case "chord", "comment": return (child as? XMLElement)?.children?.compactMap { $0.kind == .text ? $0.stringValue : nil }.joined() ?? ""
                    default: return child.stringValue ?? ""
                    }
                }.joined() ?? ""
            }.joined(separator: "\n")
            let lyrics = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }.joined(separator: "\n")
            guard !lyrics.isEmpty else { continue }
            if texts[name] == nil { order.append(name) }
            texts[name, default: []].append(lyrics)
        }
        let sections = order.map { name -> SongSection in
            let kind = sectionKind(name)
            let versions = texts[name] ?? []
            let lyrics = versions.count > 1 ? versions[0] + "\n\(PresentationSlide.languageBreak)\n" + versions[1] : versions[0]
            return SongSection(type: kind.0, number: kind.1, lyrics: lyrics)
        }
        return Song(title: title, author: authors.joined(separator: ", "), ccliNumber: ccli, sections: sections, updatedAt: Date())
    }

    /// OpenLyrics names verses "v1", "c", "c2", "p1" (pre-chorus), "b1", "e" (ending), "i" (intro).
    static func sectionKind(_ name: String) -> (SongSectionType, Int) {
        let letter = name.lowercased().first ?? "v"
        let number = Int(name.filter(\.isNumber).prefix(2)) ?? 1
        switch letter {
        case "c": return (.chorus, number)
        case "p": return (.preChorus, number)
        case "b": return (.bridge, number)
        case "e": return (.outro, number)
        case "i": return (.intro, number)
        case "o": return (.outro, number)
        default: return (.verse, number)
        }
    }
}

// MARK: - CCLI SongSelect

enum SongSelect {
    /// The .usr file SongSelect downloads: "Title=", "Author=" (| between names), "CCLI=",
    /// "Fields=" section names and "Words=" lyrics, with /t between sections and /n between lines.
    static func songFromUSR(_ text: String) -> Song? {
        var values: [String: String] = [:]
        for line in text.components(separatedBy: .newlines) {
            guard let eq = line.firstIndex(of: "=") else { continue }
            values[String(line[..<eq]).trimmingCharacters(in: .whitespaces)] = String(line[line.index(after: eq)...])
        }
        guard let title = values["Title"], !title.isEmpty, let words = values["Words"] else { return nil }
        let names = (values["Fields"] ?? "").components(separatedBy: "/t")
        var sections: [SongSection] = []
        for (i, block) in words.components(separatedBy: "/t").enumerated() {
            let lyrics = block.components(separatedBy: "/n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }.joined(separator: "\n")
            guard !lyrics.isEmpty else { continue }
            let kind = SongImport.heading(i < names.count ? names[i] : "") ?? (.verse, i + 1)
            sections.append(SongSection(type: kind.0, number: kind.1, lyrics: lyrics))
        }
        let authors = (values["Author"] ?? "").components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Song(title: title, author: authors.joined(separator: ", "), ccliNumber: values["CCLI"] ?? values["SongID"] ?? "",
                    sections: sections, updatedAt: Date())
    }

    /// SongSelect's "Lyrics" text download, and plain text: title on the first line, sections
    /// under headings, then credit lines ("CCLI Song # 1234567", "© …", "For use solely with…").
    static func songFromText(_ text: String, fallbackTitle: String) -> Song? {
        var lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeFirst() }
        guard let first = lines.first else { return nil }
        var title = first.trimmingCharacters(in: .whitespaces)
        if SongImport.heading(title) != nil { title = fallbackTitle } else { lines.removeFirst() }

        var ccli = "", author = ""
        var lyricLines: [String] = []
        var inCredits = false
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            if let range = trimmed.range(of: #"CCLI Song #?\s*(\d+)"#, options: [.regularExpression, .caseInsensitive]) {
                ccli = trimmed[range].filter(\.isNumber)
                inCredits = true // everything after this is credits
                continue
            }
            let isCredit = lower.hasPrefix("ccli license") || lower.hasPrefix("ccli licence") || lower.hasPrefix("for use solely")
                || lower.hasPrefix("©") || lower.hasPrefix("(c)") || lower.hasPrefix("copyright") || lower.hasPrefix("public domain")
                || lower.contains("songselect")
            if inCredits {
                // The writers come first, with | between names.
                if author.isEmpty, !trimmed.isEmpty, !isCredit { author = trimmed.replacingOccurrences(of: " | ", with: ", ") }
                continue
            }
            if isCredit { continue }
            lyricLines.append(trimmed)
        }
        let sections = SongImport.sections(fromLyrics: lyricLines.joined(separator: "\n"))
        guard !sections.isEmpty else { return nil }
        return Song(title: title.isEmpty ? fallbackTitle : title, author: author, ccliNumber: ccli, sections: sections, updatedAt: Date())
    }
}

// MARK: - EasyWorship

/// EasyWorship 6 and 7 keep songs in `Songs.db` (titles, authors, CCLI numbers) and the words,
/// as RTF, in `SongWords.db` beside it. Read the same way OpenLP's importer does.
enum EasyWorshipLibrary {
    static func songs(at url: URL) throws -> [Song] {
        let folder = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
        let songsDB = folder.appendingPathComponent("Songs.db")
        let wordsDB = folder.appendingPathComponent("SongWords.db")
        guard FileManager.default.fileExists(atPath: songsDB.path) else { throw SongImport.Failure.unreadable(url.lastPathComponent) }

        var info: [Int64: (title: String, author: String, ccli: String)] = [:]
        try query(songsDB, "SELECT rowid, title, author, vendor_id FROM song") { row in
            info[row.int(0)] = (row.text(1), row.text(2), row.text(3))
        }
        var words: [Int64: String] = [:]
        if FileManager.default.fileExists(atPath: wordsDB.path) {
            try query(wordsDB, "SELECT song_id, words FROM word") { row in words[row.int(0)] = row.text(1) }
        }
        return info.keys.sorted().compactMap { id in
            guard let song = info[id], !song.title.isEmpty, let rtf = words[id] else { return nil }
            let sections = SongImport.sections(fromLyrics: plainText(fromRTF: rtf))
            guard !sections.isEmpty else { return nil }
            return Song(title: song.title, author: song.author, ccliNumber: song.ccli, sections: sections, updatedAt: Date())
        }
    }

    static func plainText(fromRTF rtf: String) -> String {
        guard rtf.hasPrefix("{\\rtf"), let data = rtf.data(using: .utf8),
              let attributed = try? NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.rtf],
                                                       documentAttributes: nil) else { return rtf }
        return attributed.string
    }

    struct Row {
        let stmt: OpaquePointer
        func int(_ i: Int32) -> Int64 { sqlite3_column_int64(stmt, i) }
        func text(_ i: Int32) -> String { sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? "" }
    }

    static func query(_ url: URL, _ sql: String, _ each: (Row) -> Void) throws {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw SongImport.Failure.unreadable(url.lastPathComponent)
        }
        defer { sqlite3_close(db) }
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw SongImport.Failure.unreadable(url.lastPathComponent)
        }
        defer { sqlite3_finalize(stmt) }
        while sqlite3_step(stmt) == SQLITE_ROW { each(Row(stmt: stmt)) }
    }
}
