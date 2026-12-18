import Foundation

/// A Bible translation. The 11 bundled ones are public domain; churches can add others they own
/// or are licensed for (Settings → Bibles). Saved by name, as "KJV (King James Version)", so setup
/// files from before added translations still open.
public struct BibleTranslation: RawRepresentable, Hashable, Identifiable, Codable, Sendable {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }
    public init(code: String, name: String) { self.rawValue = "\(code) (\(name))" }

    public static let kjv = BibleTranslation(rawValue: "KJV (King James Version)")
    public static let bsb = BibleTranslation(rawValue: "BSB (Berean Standard Bible)")
    public static let web = BibleTranslation(rawValue: "WEB (World English Bible)")
    public static let nheb = BibleTranslation(rawValue: "NHEB (New Heart English Bible)")
    public static let asv = BibleTranslation(rawValue: "ASV (American Standard Version)")
    public static let bbe = BibleTranslation(rawValue: "BBE (Bible in Basic English)")
    public static let ylt = BibleTranslation(rawValue: "YLT (Young's Literal Translation)")
    public static let dby = BibleTranslation(rawValue: "DBY (Darby Translation)")
    public static let wbt = BibleTranslation(rawValue: "WBT (Webster's Bible)")
    public static let drc = BibleTranslation(rawValue: "DRC (Douay-Rheims Challoner)")
    public static let gnv = BibleTranslation(rawValue: "GNV (Geneva Bible 1599)")

    public static let builtIn: [BibleTranslation] = [.kjv, .bsb, .web, .nheb, .asv, .bbe, .ylt, .dby, .wbt, .drc, .gnv]

    /// Bundled ones first, then those the church added.
    public static var allCases: [BibleTranslation] {
        builtIn + BibleLibrary.shared.translations.map { BibleTranslation(code: $0.code, name: $0.name) }
    }

    public var id: String { rawValue }
    public var isBuiltIn: Bool { Self.builtIn.contains(self) }

    /// Code stored in the database's `translation` column ("KJV").
    public var code: String {
        rawValue.components(separatedBy: " (").first ?? rawValue
    }

    /// The name inside the brackets.
    public var fullName: String {
        guard let open = rawValue.firstIndex(of: "("), rawValue.hasSuffix(")") else { return rawValue }
        return String(rawValue[rawValue.index(after: open)..<rawValue.index(before: rawValue.endIndex)])
    }

    private static let shortNames: [String: String] = [
        "KJV": "King James", "BSB": "Berean Standard", "WEB": "World English", "NHEB": "New Heart English",
        "ASV": "American Std", "BBE": "Basic English", "YLT": "Young's Literal", "DBY": "Darby",
        "WBT": "Webster", "DRC": "Douay-Rheims", "GNV": "Geneva 1599",
    ]

    public var displayName: String { isBuiltIn ? (Self.shortNames[code] ?? fullName) : fullName }

    /// An added translation read online from API.Bible.
    public var isOnline: Bool { BibleLibrary.shared.entry(code: code)?.kind == "online" }

    /// The copyright line an added translation must show.
    public var copyright: String? { BibleLibrary.shared.entry(code: code)?.copyright }

    /// The translation with this code, if it's installed.
    public static func withCode(_ code: String) -> BibleTranslation? { allCases.first { $0.code == code } }
}

public struct BibleBook: Identifiable, Hashable, Sendable, Codable {
    public let id: Int // 1..66
    public let name: String
    public let testament: String // "OT" or "NT"
    public let totalChapters: Int
    
    public init(id: Int, name: String, testament: String, totalChapters: Int) {
        self.id = id
        self.name = name
        self.testament = testament
        self.totalChapters = totalChapters
    }
    
    public var isOldTestament: Bool { testament == "OT" }
    public var isNewTestament: Bool { testament == "NT" }
}

public struct ScriptureVerse: Identifiable, Hashable, Sendable, Codable {
    public let id: String // e.g. "JHN.3.16.KJV"
    public var book: String
    public var chapter: Int
    public var verse: Int
    public var text: String
    public var translation: BibleTranslation
    
    public init(
        book: String,
        chapter: Int,
        verse: Int,
        text: String,
        translation: BibleTranslation = .kjv
    ) {
        self.id = "\(book).\(chapter).\(verse).\(translation.code)"
        self.book = book
        self.chapter = chapter
        self.verse = verse
        self.text = text
        self.translation = translation
    }
    
    public var referenceDisplay: String {
        "\(book) \(chapter):\(verse) (\(translation.code))"
    }
}

public struct ScriptureQuery: Hashable, Sendable {
    public var book: String
    public var chapter: Int
    public var startVerse: Int
    public var endVerse: Int
    public var translation: BibleTranslation
    
    public init(book: String, chapter: Int, startVerse: Int, endVerse: Int = 0, translation: BibleTranslation = .kjv) {
        self.book = book
        self.chapter = chapter
        self.startVerse = startVerse
        self.endVerse = endVerse == 0 ? startVerse : endVerse
        self.translation = translation
    }
    
    public var citation: String {
        if startVerse == endVerse {
            return "\(book) \(chapter):\(startVerse)"
        } else {
            return "\(book) \(chapter):\(startVerse)-\(endVerse)"
        }
    }
}
