import Foundation
import AppKit
import UniformTypeIdentifiers

/// Announcement flyers: images, plus PDF pages split into images. Saved app-wide so the same
/// flyers are ready every week. Files are referenced where they are; PDF pages are copied.
@MainActor
public final class FlyerStore: ObservableObject {
    public static let shared = FlyerStore()
    
    @Published public private(set) var flyers: [URL] = []
    
    /// Stable id so the flyers item keeps its identity while live (loop, Next).
    public static let itemID = UUID(uuidString: "F1E70000-0000-4000-8000-000000000001")!
    
    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AetherCast", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("flyers.json")
    }
    
    public init() {
        if let data = try? Data(contentsOf: fileURL), let saved = try? JSONDecoder().decode([URL].self, from: data) {
            flyers = saved.filter { FileManager.default.fileExists(atPath: $0.path) }
        }
    }
    
    /// All flyers as one schedule item, one full-screen slide each.
    public var item: ScheduleItem {
        ScheduleItem(
            id: Self.itemID,
            title: "Flyers",
            subtitle: "\(flyers.count) flyer\(flyers.count == 1 ? "" : "s")",
            type: .media,
            slides: flyers.map { PresentationSlide(title: $0.deletingPathExtension().lastPathComponent, bodyText: "", background: .document($0)) }
        )
    }
    
    /// Adds images directly and splits PDFs into one image per page.
    public func add(_ urls: [URL]) async {
        var added: [URL] = []
        for url in urls {
            if url.pathExtension.lowercased() == "pdf" {
                if let pages = try? SlideImporter.renderPages(of: url, name: url.deletingPathExtension().lastPathComponent) {
                    added += pages
                }
            } else if MediaLibrary.kind(of: url) == .image, !flyers.contains(url) {
                added.append(url)
            }
        }
        flyers += added
        save()
    }
    
    public func chooseAndAdd() async {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.image, .pdf]
        panel.message = "Choose flyer images or a PDF"
        panel.prompt = "Add"
        guard panel.runModal() == .OK else { return }
        await add(panel.urls)
    }
    
    public func remove(_ url: URL) {
        flyers.removeAll { $0 == url }
        save()
    }
    
    public func move(from source: IndexSet, to destination: Int) {
        flyers.move(fromOffsets: source, toOffset: destination)
        save()
    }
    
    private func save() {
        if let data = try? JSONEncoder().encode(flyers) { try? data.write(to: fileURL) }
    }
}
