import Foundation
import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Default look for slides: background plus text style.
public struct PresentationTheme: Codable, Hashable, Sendable {
    public var background: SlideBackground
    public var textStyle: SlideTextStyle

    public init(background: SlideBackground, textStyle: SlideTextStyle = .standard) {
        self.background = background
        self.textStyle = textStyle
    }
}

/// Look and position of the scripture/lyric lower third.
public struct LowerThirdStyle: Codable, Hashable, Sendable {
    public enum Position: String, Codable, CaseIterable, Sendable { case left = "Left", center = "Centre" }
    public enum Size: String, Codable, CaseIterable, Sendable {
        case small = "Small", medium = "Medium", large = "Large"
        var scale: Double { self == .small ? 0.8 : (self == .large ? 1.25 : 1) }
    }
    
    public var position: Position = .left
    public var size: Size = .medium
    public var showsReference = true
    /// Background opacity, 0.3–1.
    public var opacity: Double = 0.85
    
    public init() {}
}

/// What the Logo button shows.
public struct LogoSettings: Codable, Hashable, Sendable {
    /// PNG/JPG of the church logo; nil uses a cross symbol.
    public var imageURL: URL?
    /// Logo width as a fraction of the screen width.
    public var size: Double = 0.4
    /// Show the logo over the slides theme background, or on plain black.
    public var usesThemeBackground = true
    
    public init() {}
}

/// App-wide default themes: one for scripture, one for songs and every other slide.
/// A slide's own background or text style always wins over its theme.
@MainActor
public final class ThemeStore: ObservableObject {
    public static let shared = ThemeStore()

    @Published public var scripture: PresentationTheme { didSet { save() } }
    @Published public var slides: PresentationTheme { didSet { save() } }
    @Published public var lowerThird: LowerThirdStyle { didSet { save() } }
    /// Church logo shown by the Logo button (nil = built-in cross symbol).
    @Published public var logo: LogoSettings { didSet { save() } }

    private static let key = "presentationThemes.v1"

    private struct Stored: Codable {
        var scripture: PresentationTheme
        var slides: PresentationTheme
        var lowerThird: LowerThirdStyle?   // absent in older saves
        var logo: LogoSettings?
    }

    public init() {
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            scripture = stored.scripture
            slides = stored.slides
            lowerThird = stored.lowerThird ?? LowerThirdStyle()
            logo = stored.logo ?? LogoSettings()
        } else {
            scripture = PresentationTheme(background: .motion(SyntheticPatternType.goldenGlory.rawValue))
            slides = PresentationTheme(background: .motion(SyntheticPatternType.celestialNebula.rawValue))
            lowerThird = LowerThirdStyle()
            logo = LogoSettings()
        }
    }

    /// Called when a media item is removed: themes using it fall back to their defaults.
    public func mediaRemoved(_ background: SlideBackground) {
        if scripture.background == background { scripture.background = .motion(SyntheticPatternType.goldenGlory.rawValue) }
        if slides.background == background { slides.background = .motion(SyntheticPatternType.celestialNebula.rawValue) }
    }
    
    public func theme(for type: ScheduleItemType?) -> PresentationTheme {
        type == .scripture ? scripture : slides
    }

    private func save() {
        if let data = try? JSONEncoder().encode(Stored(scripture: scripture, slides: slides, lowerThird: lowerThird, logo: logo)) {
            UserDefaults.standard.set(data, forKey: Self.key)
        }
    }
}

// MARK: - Media library

public struct MediaItem: Identifiable, Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case image, video }

    public var id: UUID
    public var url: URL
    public var kind: Kind

    public var name: String { url.deletingPathExtension().lastPathComponent }

    public var background: SlideBackground {
        kind == .image ? .image(url) : .video(url)
    }
}

/// Images and videos the user has imported for slide backgrounds and inputs.
/// Files stay where they are; the library stores references.
@MainActor
public final class MediaLibrary: ObservableObject {
    public static let shared = MediaLibrary()

    @Published public private(set) var items: [MediaItem] = []

    private var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AetherCast", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("media-library.json")
    }

    public init() {
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([MediaItem].self, from: data) {
            // Drop files that were moved or deleted since last launch.
            items = saved.filter { FileManager.default.fileExists(atPath: $0.url.path) }
        }
    }

    public static func kind(of url: URL) -> MediaItem.Kind? {
        guard let type = UTType(filenameExtension: url.pathExtension) else { return nil }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        return nil
    }

    /// Adds supported files; returns the items that were added or already present.
    @discardableResult
    public func add(_ urls: [URL]) -> [MediaItem] {
        var result: [MediaItem] = []
        for url in urls {
            if let existing = items.first(where: { $0.url == url }) {
                result.append(existing)
                continue
            }
            guard let kind = Self.kind(of: url) else { continue }
            let item = MediaItem(id: UUID(), url: url, kind: kind)
            items.append(item)
            result.append(item)
        }
        save()
        return result
    }

    public func remove(_ item: MediaItem) {
        items.removeAll { $0.id == item.id }
        save()
    }

    /// Shows an open panel for images and videos and adds the chosen files.
    @discardableResult
    public func importWithPanel() -> [MediaItem] {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.image, .movie]
        panel.prompt = "Import"
        panel.message = "Choose images or videos to use as backgrounds"
        guard panel.runModal() == .OK else { return [] }
        return add(panel.urls)
    }

    private func save() {
        if let data = try? JSONEncoder().encode(items) {
            try? data.write(to: fileURL)
        }
    }
}
