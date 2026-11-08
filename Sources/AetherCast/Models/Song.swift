import Foundation

public enum SongSectionType: String, CaseIterable, Identifiable, Codable, Sendable {
    case verse = "Verse"
    case chorus = "Chorus"
    case bridge = "Bridge"
    case preChorus = "Pre-Chorus"
    case tag = "Tag"
    case intro = "Intro"
    case outro = "Outro"
    
    public var id: String { rawValue }
    
    public var shortBadge: String {
        switch self {
        case .verse: return "V"
        case .chorus: return "C"
        case .bridge: return "B"
        case .preChorus: return "PC"
        case .tag: return "T"
        case .intro: return "IN"
        case .outro: return "OUT"
        }
    }
}

public struct SongSection: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var type: SongSectionType
    public var number: Int
    public var label: String { "\(type.rawValue) \(number > 0 ? "\(number)" : "")".trimmingCharacters(in: .whitespaces) }
    public var lyrics: String
    
    public init(id: UUID = UUID(), type: SongSectionType, number: Int = 1, lyrics: String) {
        self.id = id
        self.type = type
        self.number = number
        self.lyrics = lyrics
    }
}

public struct Song: Identifiable, Hashable, Sendable, Codable {
    public let id: UUID
    public var title: String
    public var author: String
    public var key: String
    public var tempo: Int
    public var ccliNumber: String
    public var sections: [SongSection]
    public var defaultBackgroundMotionIndex: Int
    /// Last edit time; the newer copy wins when libraries from two computers are merged.
    public var updatedAt: Date?
    
    public init(
        id: UUID = UUID(),
        title: String,
        author: String,
        key: String = "G",
        tempo: Int = 72,
        ccliNumber: String = "",
        sections: [SongSection],
        defaultBackgroundMotionIndex: Int = 0,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.key = key
        self.tempo = tempo
        self.ccliNumber = ccliNumber
        self.sections = sections
        self.defaultBackgroundMotionIndex = defaultBackgroundMotionIndex
        self.updatedAt = updatedAt
    }
}
