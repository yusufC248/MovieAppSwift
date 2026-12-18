//
//  MovieSearchRepository.swift
//  MovieAppSwift
//

nonisolated protocol MovieSearchRepository: Sendable {
    /// Returns one page of movies whose title matches `query`. Pages start at 1.
    func searchMovies(query: String, page: Int) async throws(AppError) -> MoviePage
}
