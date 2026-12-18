//
//  SearchMoviesUseCase.swift
//  MovieAppSwift
//

import Foundation

nonisolated struct SearchMoviesUseCase: Sendable {

    private let repository: any MovieSearchRepository

    init(repository: any MovieSearchRepository) {
        self.repository = repository
    }

    /// Returns one page of movies matching the query. Pages start at 1.
    /// Surrounding spaces are ignored; a blank query returns no movies without a request.
    func execute(query: String, page: Int) async throws(AppError) -> MoviePage {
        let trimmed = Self.normalized(query)
        guard !trimmed.isEmpty else {
            return MoviePage(movies: [], page: page, totalPages: 0)
        }
        return try await repository.searchMovies(query: trimmed, page: page)
    }

    static func normalized(_ query: String) -> String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
