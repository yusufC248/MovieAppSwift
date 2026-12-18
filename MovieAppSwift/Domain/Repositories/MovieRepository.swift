//
//  MovieRepository.swift
//  MovieAppSwift
//

nonisolated protocol MovieRepository: Sendable {
    /// Returns one page of movies in the given genre. Pages start at 1.
    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage

    /// Returns full information about one movie.
    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails
}
