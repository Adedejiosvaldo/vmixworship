import Foundation
import AppKit
import Combine
import UniformTypeIdentifiers

/// Remembers which songs went live and when, for the church's CCLI copy report.
/// A song counts once per day, however often its slides change.
@MainActor
public final class SongUsageLog: ObservableObject {
    public static let shared = SongUsageLog()

    public struct Entry: Codable, Hashable, Sendable {
        public var date: Date
        public var title: String
        public var author: String
        public var ccliNumber: String
    }

    @Published public private(set) var entries: [Entry] = []
    @Published public var isRecording: Bool { didSet { UserDefaults.standard.set(isRecording, forKey: "songUse.recording") } }

    private let fileURL: URL
    private var calendar = Calendar.current
    private var observer: AnyCancellable?

    init(fileURL: URL = AppStorageLocation.directory.appendingPathComponent("song-use.json")) {
        self.fileURL = fileURL
        isRecording = UserDefaults.standard.object(forKey: "songUse.recording") as? Bool ?? true
        if let data = try? Data(contentsOf: fileURL), let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    /// Starts listening for songs going live.
    public func watch(_ fusion: FusionEngine) {
        observer = fusion.$activeItem
            .compactMap { $0 }
            .removeDuplicates { $0.id == $1.id }
            .sink { [weak self] item in self?.record(item) }
    }

    func record(_ item: ScheduleItem, at date: Date = Date()) {
        guard isRecording, item.type == .song else { return }
        let ccli = Self.ccliNumber(item)
        let already = entries.contains {
            calendar.isDate($0.date, inSameDayAs: date)
                && $0.title.caseInsensitiveCompare(item.title) == .orderedSame
                && $0.ccliNumber == ccli
        }
        guard !already else { return }
        entries.append(Entry(date: date, title: item.title, author: item.subtitle, ccliNumber: ccli))
        save()
    }

    /// From the slide footer ("Writer • CCLI 1234567"), or the library.
    static func ccliNumber(_ item: ScheduleItem) -> String {
        for slide in item.slides {
            if let footer = slide.footerText, let range = footer.range(of: #"CCLI\s*#?\s*(\d+)"#, options: .regularExpression) {
                return footer[range].filter(\.isNumber)
            }
        }
        let probe = Song(title: item.title, author: item.subtitle, sections: [])
        return SongStore.shared.match(probe)?.ccliNumber ?? ""
    }

    /// Songs used between two dates, most used first, as the CCLI report needs them.
    public func report(from start: Date, to end: Date) -> [(title: String, author: String, ccli: String, count: Int, dates: [Date])] {
        let first = calendar.startOfDay(for: start)
        let last = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: end)) ?? end
        let inRange = entries.filter { $0.date >= first && $0.date < last }
        let grouped = Dictionary(grouping: inRange) { "\($0.title.lowercased())|\($0.ccliNumber)" }
        return grouped.values.map { uses in
            (uses[0].title, uses[0].author, uses[0].ccliNumber, uses.count, uses.map(\.date).sorted())
        }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.title < $1.title }
    }

    public func csv(from start: Date, to end: Date) -> String {
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        func cell(_ value: String) -> String {
            value.contains(",") || value.contains("\"") || value.contains("\n")
                ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : value
        }
        var lines = ["Title,Author,CCLI Song Number,Times Used,Dates"]
        for row in report(from: start, to: end) {
            lines.append([row.title, row.author, row.ccli, String(row.count), row.dates.map(day.string).joined(separator: " ")]
                .map(cell).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    public func exportWithPanel(from start: Date, to end: Date) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "Song use \(day.string(from: start)) to \(day.string(from: end)).csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try csv(from: start, to: end).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            AppState.shared.showNotice(OperatorNotice(message: "The report wasn't saved: \(error.localizedDescription)"))
        }
    }

    public func clear() {
        entries.removeAll()
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(entries) { try? data.write(to: fileURL, options: .atomic) }
    }
}
