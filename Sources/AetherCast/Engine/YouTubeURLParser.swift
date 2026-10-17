import Foundation

public struct YouTubeURLParser: Sendable {
    /// Extracts standard 11-character YouTube video ID from various URL formats:
    /// - https://www.youtube.com/watch?v=VIDEO_ID
    /// - https://youtu.be/VIDEO_ID
    /// - https://youtube.com/embed/VIDEO_ID
    /// - https://www.youtube.com/live/VIDEO_ID
    /// - https://m.youtube.com/watch?v=VIDEO_ID
    /// - https://www.youtube.com/shorts/VIDEO_ID
    /// Returns nil if not a recognized YouTube URL or ID.
    public static func extractVideoId(from urlString: String) -> String? {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        
        // If the user directly pasted an 11-char video ID (e.g. dQw4w9WgXcQ)
        if trimmed.count == 11 && trimmed.range(of: "^[a-zA-Z0-9_-]{11}$", options: .regularExpression) != nil {
            return trimmed
        }
        
        guard let url = URL(string: trimmed) else { return nil }
        let host = (url.host ?? "").lowercased()
        
        // Short URL: youtu.be/<id>
        if host.contains("youtu.be") {
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let components = path.components(separatedBy: "/")
            if let first = components.first, !first.isEmpty {
                return cleanId(first)
            }
        }
        
        // Standard YouTube hosts: youtube.com, www.youtube.com, m.youtube.com, etc.
        if host.contains("youtube.com") {
            // Check query param v=...
            if let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
               let queryItems = components.queryItems,
               let vItem = queryItems.first(where: { $0.name == "v" })?.value,
               !vItem.isEmpty {
                return cleanId(vItem)
            }
            
            // Check path forms: /embed/<id>, /live/<id>, /v/<id>, /shorts/<id>
            let path = url.path
            let patterns = [
                "/embed/([a-zA-Z0-9_-]+)",
                "/live/([a-zA-Z0-9_-]+)",
                "/v/([a-zA-Z0-9_-]+)",
                "/shorts/([a-zA-Z0-9_-]+)"
            ]
            
            for pattern in patterns {
                if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                   let match = regex.firstMatch(in: path, options: [], range: NSRange(location: 0, length: path.utf16.count)) {
                    if let range = Range(match.range(at: 1), in: path) {
                        return cleanId(String(path[range]))
                    }
                }
            }
        }
        
        return nil
    }
    
    private static func cleanId(_ raw: String) -> String {
        // Strip any remaining query string or hash characters
        let cleaned = raw.components(separatedBy: "?")[0].components(separatedBy: "&")[0].components(separatedBy: "#")[0]
        return cleaned
    }
    
    public static func watchURL(for videoId: String) -> URL? {
        URL(string: "https://www.youtube.com/watch?v=\(videoId)")
    }
    
    public static func embedURL(for videoId: String) -> URL? {
        URL(string: "https://www.youtube-nocookie.com/embed/\(videoId)?autoplay=1&playsinline=1&rel=0&modestbranding=1&enablejsapi=1")
    }
    
    public static func thumbnailURL(for videoId: String) -> URL? {
        URL(string: "https://img.youtube.com/vi/\(videoId)/hqdefault.jpg")
    }
}
