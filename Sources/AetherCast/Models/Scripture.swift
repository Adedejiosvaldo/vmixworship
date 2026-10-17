import Foundation

public enum BibleTranslation: String, CaseIterable, Identifiable, Codable, Sendable {
    case kjv = "KJV (King James Version)"
    case asv = "ASV (American Standard Version)"
    case bbe = "BBE (Bible in Basic English)"
    case web = "WEB (World English Bible)"
    
    public var id: String { rawValue }
    public var code: String {
        switch self {
        case .kjv: return "KJV"
        case .asv: return "ASV"
        case .bbe: return "BBE"
        case .web: return "WEB"
        }
    }
    public var displayName: String {
        switch self {
        case .kjv: return "King James"
        case .asv: return "American Std"
        case .bbe: return "Basic English"
        case .web: return "World English"
        }
    }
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
