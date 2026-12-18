//
//  TMDBEndpoints.swift
//  MovieAppSwift
//

import Foundation

/// TMDB API endpoints, relative to `NetworkConfiguration.baseURL`.
nonisolated extension Endpoint {

    /// https://developer.themoviedb.org/reference/genre-movie-list
    static let movieGenres = Endpoint(path: "genre/movie/list")

    /// Movies in one genre, most popular first. Pages start at 1.
    /// https://developer.themoviedb.org/reference/discover-movie
    static func discoverMovies(genreID: Int, page: Int) -> Endpoint {
        Endpoint(path: "discover/movie", queryItems: [
            URLQueryItem(name: "with_genres", value: String(genreID)),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "sort_by", value: "popularity.desc"),
            URLQueryItem(name: "include_adult", value: "false"),
            URLQueryItem(name: "include_video", value: "false")
        ])
    }

    /// Full information about one movie.
    /// https://developer.themoviedb.org/reference/movie-details
    static func movieDetails(movieID: Int) -> Endpoint {
        Endpoint(path: "movie/\(movieID)")
    }

    /// One page of user reviews for a movie. Pages start at 1.
    /// https://developer.themoviedb.org/reference/movie-reviews
    static func movieReviews(movieID: Int, page: Int) -> Endpoint {
        Endpoint(path: "movie/\(movieID)/reviews", queryItems: [
            URLQueryItem(name: "page", value: String(page))
        ])
    }

    /// Trailers, teasers and clips for a movie, on YouTube and other sites.
    /// https://developer.themoviedb.org/reference/movie-videos
    static func movieVideos(movieID: Int) -> Endpoint {
        Endpoint(path: "movie/\(movieID)/videos")
    }

    /// Movies whose title matches the query. Pages start at 1.
    /// https://developer.themoviedb.org/reference/search-movie
    static func searchMovies(query: String, page: Int) -> Endpoint {
        Endpoint(path: "search/movie", queryItems: [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "include_adult", value: "false")
        ])
    }
}
