import Foundation
import AppKit
import Combine

/// Keeps the song library in a folder that iCloud Drive, OneDrive, Dropbox or a
/// network share syncs, so every AetherCast computer (Mac or Windows) has the same
/// songs. The file format is shared with the Windows app (docs/FORMAT.md).
@MainActor
public final class LibrarySync: ObservableObject {
    public static let shared = LibrarySync()
    public static let fileName = "AetherCast Library.json"

    @Published public private(set) var folder: URL?
    @Published public private(set) var status = ""

    private var lastModified: Date?
    private var busy = false
    private var again = false
    private var observer: AnyCancellable?
    private var pollTask: Task<Void, Never>?
    private var applyingRemote = false

    private init() {
        if let path = UserDefaults.standard.string(forKey: "libraryFolder"), !path.isEmpty {
            folder = URL(fileURLWithPath: path, isDirectory: true)
        }
    }

    public var libraryURL: URL? { folder?.appendingPathComponent(Self.fileName) }
    public var servicesFolder: URL? { folder?.appendingPathComponent("Services", isDirectory: true) }

    /// Called once at launch.
    public func start() {
        observer = SongStore.shared.$songs
            .dropFirst()
            .debounce(for: .milliseconds(800), scheduler: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, !self.applyingRemote else { return }
                self.syncNow()
            }
        pollTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard let self, let url = self.libraryURL, !self.busy else { continue }
                let modified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
                if modified != self.lastModified { self.syncNow() }
            }
        }
        if folder != nil { syncNow() }
    }

    public func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Share Library Here"
        panel.message = "Choose a folder that iCloud Drive, OneDrive, Dropbox or a network share keeps in sync"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        folder = url
        UserDefaults.standard.set(url.path, forKey: "libraryFolder")
        lastModified = nil
        syncNow()
    }

    public func stopSharing() {
        folder = nil
        status = ""
        UserDefaults.standard.removeObject(forKey: "libraryFolder")
    }

    /// Merges the local library with the shared file and updates whichever side is behind.
    public func syncNow() {
        guard let url = libraryURL else { return }
        if busy { again = true; return }
        busy = true
        defer {
            busy = false
            if again { again = false; syncNow() }
        }
        let store = SongStore.shared
        do {
            var remote: (songs: [Song], deleted: [LibraryDeletion]) = ([], [])
            let exists = FileManager.default.fileExists(atPath: url.path)
            if exists {
                let doc = try Interchange.decodeLibrary(Data(contentsOf: url))
                remote = ((doc.songs ?? []).map(Interchange.song(from:)), doc.deleted ?? [])
            }
            let merged = Interchange.merge((store.songs, store.deleted), remote)
            // Compare content (not section ids, which are regenerated on every read).
            let content = { (songs: [Song]) in Set(songs.map(Interchange.song)) }
            let mergedContent = content(merged.songs)
            if mergedContent != content(store.songs) || Set(merged.deleted) != Set(store.deleted) {
                applyingRemote = true
                store.replaceAll(songs: merged.songs, deleted: merged.deleted)
                applyingRemote = false
            }
            if !exists || mergedContent != content(remote.songs) || Set(merged.deleted) != Set(remote.deleted) {
                let doc = InterchangeLibrary(updatedAt: Interchange.isoString(Date()),
                                             songs: merged.songs.map(Interchange.song), deleted: merged.deleted)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Interchange.encode(doc).write(to: url, options: .atomic)
            }
            lastModified = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            let time = DateFormatter.localizedString(from: Date(), dateStyle: .none, timeStyle: .short)
            status = "Synced \(merged.songs.count) songs at \(time)"
        } catch {
            status = "Couldn't sync: \(error.localizedDescription)"
        }
    }
}
