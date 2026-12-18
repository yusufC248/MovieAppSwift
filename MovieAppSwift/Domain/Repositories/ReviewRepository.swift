//
//  ReviewRepository.swift
//  MovieAppSwift
//

nonisolated protocol ReviewRepository: Sendable {
    /// Returns one page of a movie's reviews. Pages start at 1.
    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage
}
