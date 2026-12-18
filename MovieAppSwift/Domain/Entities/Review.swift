//
//  Review.swift
//  MovieAppSwift
//

import Foundation

/// A user review of a movie. Every optional field may be missing from TMDB.
nonisolated struct Review: Identifiable, Hashable, Sendable {
    let id: String
    /// Display name, or an empty string when TMDB has none.
    let author: String
    let content: String?
    /// The author's rating from 0 to 10. `nil` when they gave none.
    let rating: Double?
    let createdAt: Date?
}

/// One page of a movie's reviews.
nonisolated struct ReviewPage: Equatable, Sendable {
    let reviews: [Review]
    let page: Int
    let totalPages: Int
}
