//
//  TMDBImage.swift
//  MovieAppSwift
//

import Foundation

/// Builds TMDB image URLs from the relative paths the API returns.
/// https://developer.themoviedb.org/docs/image-basics
nonisolated enum TMDBImage {

    private static let baseURL = URL(string: "https://image.tmdb.org/t/p")!

    /// Poster sized for list rows.
    static func posterURL(path: String?, size: String = "w185") -> URL? {
        guard let path, !path.isEmpty else { return nil }
        return baseURL.appending(path: size).appending(path: path)
    }

    /// Wide image for the top of the details screen.
    static func backdropURL(path: String?, size: String = "w780") -> URL? {
        posterURL(path: path, size: size)
    }
}
