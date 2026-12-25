import Foundation
import AppKit
import CryptoKit
import UniformTypeIdentifiers

// The file formats shared with AetherCast for Windows (docs/FORMAT.md).
// Every field is optional on read so files from either app, old or new, open.

public struct LibraryDeletion: Codable, Hashable, Sendable {
    public var id: String
    public var at: String
}

public struct InterchangeSection: Codable, Hashable, Sendable {
    public var type: String?
    public var number: Int?
    public var lyrics: String?
}

public struct InterchangeSong: Codable, Hashable, Sendable {
    public var id: String?
    public var title: String?
    public var author: String?
    public var key: String?
    public var tempo: Int?
    public var ccli: String?
    public var sections: [InterchangeSection]?
    public var updatedAt: String?
}

public struct InterchangeLibrary: Codable, Sendable {
    public var format: String = "aethercast.library"
    public var version: Int = 1
    public var updatedAt: String?
    public var songs: [InterchangeSong]?
    public var deleted: [LibraryDeletion]?
}

public struct InterchangeVerse: Codable, Hashable, Sendable {
    public var book: String
    public var chapter: Int
    public var verse: Int
    public var text: String
}

public struct InterchangeSlide: Codable, Hashable, Sendable {
    public var label: String?
    public var text: String?
    public var image: String?
    public var countdownSeconds: Int?
    /// Counts down to a time of day instead: minutes after midnight.
    public var countdownToMinute: Int?
}

public struct InterchangeItem: Codable, Hashable, Sendable {
    public var type: String
    public var title: String?
    public var song: InterchangeSong?
    public var translation: String?
    /// The line the translation's licence asks for, when it has one.
    public var copyright: String?
    public var verses: [InterchangeVerse]?
    public var slides: [InterchangeSlide]?
    /// Slides that play by themselves, this many seconds each, and start again.
    public var autoAdvanceSeconds: Int?
}

public struct InterchangeService: Codable, Sendable {
    public var format: String = "aethercast.service"
    public var version: Int = 1
    public var title: String?
    public var date: String?
    public var createdBy: String?
    public var items: [InterchangeItem]?
}

public enum Interchange {
    public static let serviceType = UTType(filenameExtension: "aetherservice") ?? .json

    public enum FileError: LocalizedError {
        case wrongFormat(String)
        public var errorDescription: String? {
            switch self {
            case .wrongFormat(let kind): return "This is not an AetherCast \(kind) file."
            }
        }
    }

    // MARK: Dates and ids

    // Formatters are only read after creation, which is thread-safe.
    nonisolated(unsafe) private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let isoPlain = ISO8601DateFormatter()

    public static func isoString(_ date: Date) -> String { isoFractional.string(from: date) }

    public static func date(_ string: String?) -> Date? {
        guard let string else { return nil }
        return isoFractional.date(from: string) ?? isoPlain.date(from: string)
    }

    /// Song ids are UUIDs in both apps. Anything else maps to a stable UUID so repeated syncs agree.
    public static func uuid(_ string: String?) -> UUID {
        guard let string, !string.isEmpty else { return UUID() }
        if let uuid = UUID(uuidString: string) { return uuid }
        let digest = Array(Insecure.MD5.hash(data: Data(string.utf8)))
        return UUID(uuid: (digest[0], digest[1], digest[2], digest[3], digest[4], digest[5], digest[6], digest[7],
                           digest[8], digest[9], digest[10], digest[11], digest[12], digest[13], digest[14], digest[15]))
    }

    // MARK: Songs

    public static func song(_ song: Song) -> InterchangeSong {
        InterchangeSong(
            id: song.id.uuidString,
            title: song.title,
            author: song.author,
            key: song.key,
            tempo: song.tempo,
            ccli: song.ccliNumber,
            sections: song.sections.map { InterchangeSection(type: $0.type.rawValue, number: $0.number, lyrics: $0.lyrics) },
            updatedAt: song.updatedAt.map(isoString)
        )
    }

    public static func song(from s: InterchangeSong) -> Song {
        Song(
            id: uuid(s.id),
            title: s.title ?? "Untitled",
            author: s.author ?? "",
            key: s.key ?? "",
            tempo: s.tempo ?? 0,
            ccliNumber: s.ccli ?? "",
            sections: (s.sections ?? []).compactMap { section in
                let lyrics = (section.lyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !lyrics.isEmpty else { return nil }
                return SongSection(type: SongSectionType(rawValue: section.type ?? "") ?? .verse,
                                   number: section.number ?? 0, lyrics: lyrics)
            },
            updatedAt: date(s.updatedAt)
        )
    }

    // MARK: Library

    @MainActor
    public static func library(from store: SongStore) -> InterchangeLibrary {
        InterchangeLibrary(updatedAt: isoString(Date()), songs: store.songs.map(song), deleted: store.deleted)
    }

    /// Newer `updatedAt` wins per song; a deletion removes a song unless it was edited afterwards.
    public static func merge(_ a: (songs: [Song], deleted: [LibraryDeletion]),
                             _ b: (songs: [Song], deleted: [LibraryDeletion])) -> (songs: [Song], deleted: [LibraryDeletion]) {
        var tombs: [String: Date] = [:]
        for d in a.deleted + b.deleted {
            let id = d.id.uppercased()
            guard let at = date(d.at) else { continue }
            if let cur = tombs[id], cur >= at { continue }
            tombs[id] = at
        }
        var byId: [UUID: Song] = [:]
        for s in a.songs + b.songs {
            if let cur = byId[s.id], (cur.updatedAt ?? .distantPast) >= (s.updatedAt ?? .distantPast) { continue }
            byId[s.id] = s
        }
        let songs = byId.values.filter { s in
            guard let at = tombs[s.id.uuidString.uppercased()] else { return true }
            return (s.updatedAt ?? .distantPast) > at
        }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        let cutoff = Date().addingTimeInterval(-90 * 86_400)
        let deleted = tombs.filter { $0.value > cutoff }.map { LibraryDeletion(id: $0.key, at: isoString($0.value)) }
            .sorted { $0.id < $1.id }
        return (songs, deleted)
    }

    // MARK: Service items

    /// "Verse 2" -> (.verse, 2); "Chorus" -> (.chorus, 0)
    static func section(fromLabel label: String) -> (SongSectionType, Int) {
        var words = label.split(separator: " ").map(String.init)
        var number = 0
        if let last = words.last, let n = Int(last) { number = n; words.removeLast() }
        let name = words.joined(separator: " ")
        let type = SongSectionType.allCases.first { $0.rawValue.caseInsensitiveCompare(name) == .orderedSame } ?? .verse
        return (type, number)
    }

    @MainActor
    public static func item(from scheduleItem: ScheduleItem, includeImages: Bool = true) -> InterchangeItem? {
        switch scheduleItem.type {
        case .song:
            let library = SongStore.shared.songs.first {
                $0.title == scheduleItem.title && $0.author == scheduleItem.subtitle
            }
            let rebuilt = library ?? Song(
                title: scheduleItem.title,
                author: scheduleItem.subtitle,
                ccliNumber: scheduleItem.slides.first?.footerText?.components(separatedBy: "CCLI ").dropFirst().first ?? "",
                sections: scheduleItem.slides.map { slide in
                    let (type, number) = section(fromLabel: slide.title)
                    return SongSection(type: type, number: number, lyrics: slide.bodyText)
                }
            )
            return InterchangeItem(type: "song", title: scheduleItem.title, song: song(rebuilt))
        case .scripture:
            let verses: [InterchangeVerse] = scheduleItem.slides.compactMap { slide in
                let ref = slide.headerText ?? slide.title
                guard let match = ref.range(of: #"^(.+) (\d+):(\d+)$"#, options: .regularExpression) else { return nil }
                let parts = ref[match]
                guard let colon = parts.lastIndex(of: ":"), let space = parts[..<colon].lastIndex(of: " "),
                      let chapter = Int(parts[parts.index(after: space)..<colon]),
                      let verse = Int(parts[parts.index(after: colon)...]) else { return nil }
                return InterchangeVerse(book: String(parts[..<space]), chapter: chapter, verse: verse, text: slide.bodyText)
            }
            guard !verses.isEmpty else { return nil }
            // "NIV · © Biblica": the code, then the line an added translation must show.
            let footer = scheduleItem.slides.first?.footerText ?? "KJV"
            let divider = footer.range(of: " · ")
            return InterchangeItem(type: "scripture", title: scheduleItem.title,
                                   translation: divider.map { String(footer[..<$0.lowerBound]) } ?? footer,
                                   copyright: divider.map { String(footer[$0.upperBound...]) }, verses: verses)
        default:
            let slides = scheduleItem.slides.map { slide -> InterchangeSlide in
                var image: String?
                if includeImages {
                    switch slide.background {
                    case .document(let url), .image(let url): image = jpegDataURL(url)
                    default: break
                    }
                }
                return InterchangeSlide(label: slide.title, text: slide.bodyText, image: image,
                                        countdownSeconds: slide.countdownSeconds, countdownToMinute: slide.countdownToMinute)
            }
            return InterchangeItem(type: "slides", title: scheduleItem.title, slides: slides, autoAdvanceSeconds: scheduleItem.autoAdvanceSeconds)
        }
    }

    /// Builds a schedule item. Songs are added to (or refreshed in) the library.
    @MainActor
    public static func scheduleItem(from item: InterchangeItem) -> ScheduleItem? {
        switch item.type {
        case "song":
            guard let incoming = item.song else { return nil }
            let song = SongStore.shared.merge(song(from: incoming))
            return ScheduleItem.song(song)
        case "scripture":
            // One that isn't installed here keeps its own name; the words came with the service.
            let code = item.translation ?? ""
            let translation = BibleTranslation.withCode(code) ?? (code.isEmpty ? .kjv : BibleTranslation(rawValue: code))
            let verses = (item.verses ?? []).map {
                ScriptureVerse(book: $0.book, chapter: $0.chapter, verse: $0.verse, text: $0.text, translation: translation)
            }
            guard var scripture = ScheduleItem.scripture(verses) else { return nil }
            if let copyright = item.copyright, translation.copyright == nil {
                for i in scripture.slides.indices { scripture.slides[i].footerText = "\(code) · \(copyright)" }
            }
            return scripture
        case "slides":
            let raw = item.slides ?? []
            let title = item.title ?? "Slides"
            var folder: URL?
            let slides = raw.enumerated().map { index, s -> PresentationSlide in
                var background: SlideBackground?
                if let image = s.image, let data = data(fromDataURL: image) {
                    if folder == nil { folder = importFolder(named: title) }
                    let ext = image.hasPrefix("data:image/png") ? "png" : "jpg"
                    if let folder {
                        let file = folder.appendingPathComponent(String(format: "slide-%03d.%@", index + 1, ext))
                        if (try? data.write(to: file)) != nil { background = .document(file) }
                    }
                }
                return PresentationSlide(title: s.label ?? "Slide \(index + 1)", bodyText: s.text ?? "",
                                         background: background, countdownSeconds: s.countdownSeconds,
                                         countdownToMinute: s.countdownToMinute.flatMap { (0..<1440).contains($0) ? $0 : nil })
            }
            guard !slides.isEmpty else { return nil }
            let hasImages = slides.contains { slide in
                if case .some(.document) = slide.background { return true }
                return false
            }
            let isCountdown = slides.count == 1 && slides[0].isCountdown && !hasImages
            var result = ScheduleItem(title: title, subtitle: isCountdown ? "Countdown" : "\(slides.count) slide\(slides.count == 1 ? "" : "s")",
                                      type: isCountdown ? .countdown : hasImages ? .sermon : .media, slides: slides)
            result.autoAdvanceSeconds = item.autoAdvanceSeconds.flatMap { $0 > 0 ? $0 : nil }
            return result
        default:
            return nil
        }
    }

    @MainActor
    public static func service(title: String, items: [ScheduleItem], includeImages: Bool = true) -> InterchangeService {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        return InterchangeService(title: title, date: day.string(from: Date()),
                                  createdBy: "AetherCast Studio \(version) (macOS)",
                                  items: items.compactMap { item(from: $0, includeImages: includeImages) })
    }

    // MARK: Encoding

    public static func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(value)
    }

    public static func decodeService(_ data: Data) throws -> InterchangeService {
        let doc = try JSONDecoder().decode(InterchangeService.self, from: data)
        guard doc.format == "aethercast.service" else { throw FileError.wrongFormat("service") }
        return doc
    }

    public static func decodeLibrary(_ data: Data) throws -> InterchangeLibrary {
        let doc = try JSONDecoder().decode(InterchangeLibrary.self, from: data)
        guard doc.format == "aethercast.library" else { throw FileError.wrongFormat("library") }
        return doc
    }

    // MARK: Images

    /// Re-encodes a slide image as JPEG so service files stay a reasonable size.
    static func jpegDataURL(_ url: URL) -> String? {
        guard let image = NSImage(contentsOf: url), let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.85]) else { return nil }
        return "data:image/jpeg;base64," + jpeg.base64EncodedString()
    }

    static func data(fromDataURL url: String) -> Data? {
        guard url.hasPrefix("data:"), let comma = url.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(url[url.index(after: comma)...]))
    }

    static func importFolder(named name: String) -> URL? {
        let safe = name.components(separatedBy: CharacterSet(charactersIn: "/:\\")).joined(separator: "-")
        let folder = AppStorageLocation.directory
            .appendingPathComponent("Imported Slides/\(safe) \(UUID().uuidString.prefix(8))", isDirectory: true)
        return (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil ? folder : nil
    }

    // MARK: Menu commands

    @MainActor
    public static func exportServiceWithPanel(_ appState: AppState) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [serviceType]
        panel.nameFieldStringValue = "\(appState.currentProjectName == "Untitled Setup" ? "Service" : appState.currentProjectName).aetherservice"
        panel.message = "Save the order of service so it can be opened in AetherCast on a Mac or Windows PC"
        if let folder = LibrarySync.shared.servicesFolder {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            panel.directoryURL = folder
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let doc = service(title: url.deletingPathExtension().lastPathComponent, items: appState.fusion.schedule)
            try encode(doc).write(to: url, options: .atomic)
        } catch {
            showError("The service couldn't be saved", error)
        }
    }

    @MainActor
    public static func importServiceWithPanel(_ appState: AppState) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [serviceType, .json]
        panel.allowsMultipleSelection = false
        panel.message = "Open an AetherCast service file from a Mac or Windows PC"
        if let folder = LibrarySync.shared.servicesFolder, FileManager.default.fileExists(atPath: folder.path) {
            panel.directoryURL = folder
        }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let doc = try decodeService(Data(contentsOf: url))
            let items = (doc.items ?? []).compactMap { scheduleItem(from: $0) }
            applyImported(items, title: doc.title ?? url.deletingPathExtension().lastPathComponent, to: appState)
        } catch {
            showError("The service couldn't be opened", error)
        }
    }

    /// Asks whether to replace the current service or add to it.
    @MainActor
    public static func applyImported(_ items: [ScheduleItem], title: String, to appState: AppState) {
        guard !items.isEmpty else { return }
        if appState.fusion.schedule.isEmpty {
            appState.fusion.loadSchedule(items)
            return
        }
        let alert = NSAlert()
        alert.messageText = "Open “\(title)”"
        alert.informativeText = "Replace the current service, or add these \(items.count) items to the end?"
        alert.addButton(withTitle: "Replace")
        alert.addButton(withTitle: "Add to End")
        alert.addButton(withTitle: "Cancel")
        switch alert.runModal() {
        case .alertFirstButtonReturn: appState.fusion.loadSchedule(items)
        case .alertSecondButtonReturn: items.forEach { appState.fusion.addItem($0) }
        default: break
        }
    }

    @MainActor
    public static func exportLibraryWithPanel() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "AetherCast Library.json"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try encode(library(from: SongStore.shared)).write(to: url, options: .atomic) } catch {
            showError("The library couldn't be saved", error)
        }
    }

    @MainActor
    public static func importLibraryWithPanel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let doc = try decodeLibrary(Data(contentsOf: url))
            let store = SongStore.shared
            let merged = merge((store.songs, store.deleted), ((doc.songs ?? []).map(song(from:)), doc.deleted ?? []))
            store.replaceAll(songs: merged.songs, deleted: merged.deleted)
        } catch {
            showError("The library couldn't be opened", error)
        }
    }

    @MainActor
    static func showError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
