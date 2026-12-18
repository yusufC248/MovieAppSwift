//
//  MovieVideo.swift
//  MovieAppSwift
//

import Foundation

/// A video attached to a movie, such as a trailer or a clip, hosted on a third-party site.
nonisolated struct MovieVideo: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    /// The video's identifier on `site`.
    let key: String
    /// The hosting site, such as "YouTube" or "Vimeo".
    let site: String
    /// The video's kind, such as "Trailer", "Teaser" or "Clip".
    let type: String
    let isOfficial: Bool
    let publishedAt: Date?
}

nonisolated extension MovieVideo {

    var isYouTube: Bool { site.caseInsensitiveCompare("YouTube") == .orderedSame }
    var isTrailer: Bool { type.caseInsensitiveCompare("Trailer") == .orderedSame }
    var isTeaser: Bool { type.caseInsensitiveCompare("Teaser") == .orderedSame }

    /// The YouTube video ID, or `nil` when the video is not on YouTube or its key is not a valid ID.
    var youTubeID: String? {
        guard isYouTube else { return nil }
        return YouTube.videoID(from: key)
    }

    /// Link that opens the video in the YouTube app, or in the browser when the app is missing.
    var youTubeURL: URL? {
        youTubeID.flatMap(YouTube.watchURL)
    }

    var youTubeThumbnailURL: URL? {
        youTubeID.flatMap(YouTube.thumbnailURL)
    }
}

/// YouTube video ID parsing and URL building.
nonisolated enum YouTube {

    /// YouTube video IDs are 11 characters of letters, digits, "-" and "_".
    static func isValidVideoID(_ id: String) -> Bool {
        id.count == 11 && id.unicodeScalars.allSatisfy { allowedCharacters.contains($0) }
    }

    /// Returns the video ID from a bare ID or from a YouTube link
    /// (watch, youtu.be, embed, shorts or live). Returns `nil` for anything else.
    static func videoID(from key: String) -> String? {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if isValidVideoID(trimmed) { return trimmed }

        guard let components = URLComponents(string: trimmed),
              let host = components.host?.lowercased() else { return nil }
        let pathParts = components.path.split(separator: "/").map(String.init)

        let candidate: String?
        if host == "youtu.be" || host == "www.youtu.be" {
            candidate = pathParts.first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            if pathParts.first == "watch" {
                candidate = components.queryItems?.first { $0.name == "v" }?.value
            } else if pathParts.count >= 2, ["embed", "shorts", "live", "v"].contains(pathParts[0]) {
                candidate = pathParts[1]
            } else {
                candidate = nil
            }
        } else {
            candidate = nil
        }

        guard let candidate, isValidVideoID(candidate) else { return nil }
        return candidate
    }

    static func watchURL(videoID: String) -> URL? {
        guard isValidVideoID(videoID) else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.youtube.com"
        components.path = "/watch"
        components.queryItems = [URLQueryItem(name: "v", value: videoID)]
        return components.url
    }

    static func thumbnailURL(videoID: String) -> URL? {
        guard isValidVideoID(videoID) else { return nil }
        return URL(string: "https://img.youtube.com/vi/\(videoID)/hqdefault.jpg")
    }

    private static let allowedCharacters: CharacterSet = {
        var set = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789")
        set.insert(charactersIn: "-_")
        return set
    }()
}
