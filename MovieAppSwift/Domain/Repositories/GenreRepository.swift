//
//  GenreRepository.swift
//  MovieAppSwift
//

nonisolated protocol GenreRepository: Sendable {
    /// Returns TMDB's official movie genres.
    func fetchMovieGenres() async throws(AppError) -> [Genre]
}
