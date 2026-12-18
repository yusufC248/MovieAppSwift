//
//  AppRoute.swift
//  MovieAppSwift
//

/// Screens reachable by pushing onto the root navigation stack.
/// The genre list is the stack's root and has no route.
nonisolated enum AppRoute: Hashable, Sendable {
    case movies(genreID: Int, genreName: String)
    case movieDetails(movieID: Int)
    case movieReviews(movieID: Int, movieTitle: String)
    case movieTrailers(movieID: Int, movieTitle: String)
}
