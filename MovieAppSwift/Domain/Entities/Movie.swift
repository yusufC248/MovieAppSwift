//
//  Movie.swift
//  MovieAppSwift
//

import Foundation

/// A movie as it appears in a discovery list.
nonisolated struct Movie: Identifiable, Hashable, Sendable {
    let id: Int
    let title: String
    let posterURL: URL?
    let releaseDate: Date?
    /// Average user rating from 0 to 10. `nil` when no one has rated the movie.
    let rating: Double?
}

/// One page of a paginated movie list.
nonisolated struct MoviePage: Equatable, Sendable {
    let movies: [Movie]
    let page: Int
    let totalPages: Int
}
