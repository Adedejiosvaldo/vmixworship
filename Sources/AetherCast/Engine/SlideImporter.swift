import Foundation
import AppKit
import PDFKit
import UniformTypeIdentifiers

/// Turns sermon decks into schedule items: each PDF page (or exported Keynote/PowerPoint slide)
/// becomes a full-screen slide image. Images are stored in Application Support so the schedule
/// keeps working if the original file moves.
enum SlideImporter {
    enum ImportError: LocalizedError {
        case unreadable
        case noConverter(String)
        case conversionFailed(String)
        
        var errorDescription: String? {
            switch self {
            case .unreadable:
                return "That file couldn't be opened as slides."
            case .noConverter(let ext):
                return "To import .\(ext) files, install Keynote or PowerPoint, or export the deck as PDF and import that."
            case .conversionFailed(let detail):
                return "The deck couldn't be converted (\(detail)). Try exporting it as PDF from Keynote or PowerPoint and importing the PDF."
            }
        }
    }
    
    static let supportedTypes: [UTType] = [.pdf] + ["key", "pptx", "ppt"].compactMap { UTType(filenameExtension: $0) }
    
    /// Asks for a file and imports it. Runs conversion off the main thread.
    @MainActor
    static func chooseAndImport() async throws -> ScheduleItem? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = supportedTypes
        panel.allowsMultipleSelection = false
        panel.message = "Choose a PDF, Keynote or PowerPoint file"
        panel.prompt = "Import"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        return try await importDeck(url)
    }
    
    static func importDeck(_ url: URL) async throws -> ScheduleItem {
        let ext = url.pathExtension.lowercased()
        let pdfURL: URL
        if ext == "pdf" {
            pdfURL = url
        } else {
            pdfURL = try await convertToPDF(url)
        }
        let images = try renderPages(of: pdfURL, name: url.deletingPathExtension().lastPathComponent)
        let slides = images.enumerated().map { index, imageURL in
            PresentationSlide(title: "Slide \(index + 1)", bodyText: "", background: .document(imageURL))
        }
        return ScheduleItem(
            title: url.deletingPathExtension().lastPathComponent,
            subtitle: "\(slides.count) slides",
            type: .sermon,
            slides: slides
        )
    }
    
    /// Renders each PDF page to a 1920-wide PNG.
    static func renderPages(of pdfURL: URL, name: String) throws -> [URL] {
        guard let document = PDFDocument(url: pdfURL), document.pageCount > 0 else { throw ImportError.unreadable }
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("AetherCast/Imported Slides/\(name) \(UUID().uuidString.prefix(8))", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        
        var urls: [URL] = []
        for index in 0..<document.pageCount {
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale = 1920 / max(bounds.width, 1)
            let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
            guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
                                             bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                             colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
                  let context = NSGraphicsContext(bitmapImageRep: rep) else { continue }
            let cg = context.cgContext
            cg.setFillColor(NSColor.white.cgColor)
            cg.fill(CGRect(origin: .zero, size: size))
            cg.scaleBy(x: scale, y: scale)
            cg.translateBy(x: -bounds.minX, y: -bounds.minY)
            page.draw(with: .mediaBox, to: cg)
            guard let png = rep.representation(using: .png, properties: [:]) else { continue }
            let file = folder.appendingPathComponent(String(format: "slide-%03d.png", index + 1))
            try png.write(to: file)
            urls.append(file)
        }
        guard !urls.isEmpty else { throw ImportError.unreadable }
        return urls
    }
    
    /// Exports a Keynote or PowerPoint deck to PDF using whichever app is installed.
    /// macOS asks once for permission to control that app.
    static func convertToPDF(_ url: URL) async throws -> URL {
        let ext = url.pathExtension.lowercased()
        let workspace = NSWorkspace.shared
        let hasKeynote = workspace.urlForApplication(withBundleIdentifier: "com.apple.iWork.Keynote") != nil
        let hasPowerPoint = workspace.urlForApplication(withBundleIdentifier: "com.microsoft.Powerpoint") != nil
        
        let script: String
        let output: URL
        if hasKeynote && (ext == "key" || !hasPowerPoint) {
            output = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).pdf")
            script = """
            tell application "Keynote"
                set theDoc to open POSIX file \(quoted(url.path))
                export theDoc to POSIX file \(quoted(output.path)) as PDF
                close theDoc saving no
            end tell
            """
        } else if hasPowerPoint && ext != "key" {
            // PowerPoint is sandboxed: it may only write inside its own container.
            let container = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Containers/com.microsoft.Powerpoint/Data/tmp", isDirectory: true)
            try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)
            output = container.appendingPathComponent("AetherCast-\(UUID().uuidString).pdf")
            script = """
            tell application "Microsoft PowerPoint"
                open POSIX file \(quoted(url.path))
                set thePres to active presentation
                save thePres in POSIX file \(quoted(output.path)) as save as PDF
                close thePres saving no
            end tell
            """
        } else {
            throw ImportError.noConverter(ext)
        }
        
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        process.arguments = ["-e", script]
        let errors = Pipe()
        process.standardError = errors
        try process.run()
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            process.terminationHandler = { _ in done.resume() }
        }
        guard process.terminationStatus == 0, FileManager.default.fileExists(atPath: output.path) else {
            let message = String(data: errors.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ImportError.conversionFailed(message.isEmpty ? "the app didn't produce a PDF" : message)
        }
        return output
    }
    
    private static func quoted(_ s: String) -> String {
        "\"" + s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
