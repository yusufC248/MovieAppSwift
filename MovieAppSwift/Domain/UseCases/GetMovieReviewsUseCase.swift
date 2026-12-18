//
//  GetMovieReviewsUseCase.swift
//  MovieAppSwift
//

nonisolated struct GetMovieReviewsUseCase: Sendable {

    private let repository: any ReviewRepository

    init(repository: any ReviewRepository) {
        self.repository = repository
    }

    /// Returns one page of a movie's reviews. Pages start at 1. TMDB movie IDs
    /// are positive, so any other ID fails as `.notFound` without a request.
    func execute(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        guard movieID > 0 else { throw .notFound }
        return try await repository.fetchMovieReviews(movieID: movieID, page: page)
    }
}
