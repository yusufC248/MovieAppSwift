//
//  DiscoverMoviesByGenreUseCase.swift
//  MovieAppSwift
//

nonisolated struct DiscoverMoviesByGenreUseCase: Sendable {

    private let repository: any MovieRepository

    init(repository: any MovieRepository) {
        self.repository = repository
    }

    /// Returns one page of movies in the genre. Pages start at 1.
    func execute(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        try await repository.discoverMovies(genreID: genreID, page: page)
    }
}
