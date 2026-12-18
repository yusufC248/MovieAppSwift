//
//  MovieDetails.swift
//  MovieAppSwift
//

import Foundation

/// Full information about one movie. Every optional field may be missing from TMDB.
nonisolated struct MovieDetails: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let overview: String?
    let posterURL: URL?
    let backdropURL: URL?
    let releaseDate: Date?
    /// Average user rating from 0 to 10. `nil` when no one has rated the movie.
    let rating: Double?
    let genres: [Genre]
    /// Length in minutes. `nil` when unknown.
    let runtime: Int?
    /// Release status, such as "Released" or "In Production".
    let status: String?
}
