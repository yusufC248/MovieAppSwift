//
//  GetMovieDetailsUseCase.swift
//  MovieAppSwift
//

nonisolated struct GetMovieDetailsUseCase: Sendable {

    private let repository: any MovieRepository

    init(repository: any MovieRepository) {
        self.repository = repository
    }

    /// Returns full information about one movie. TMDB movie IDs are positive,
    /// so any other ID fails as `.notFound` without a request.
    func execute(movieID: Int) async throws(AppError) -> MovieDetails {
        guard movieID > 0 else { throw .notFound }
        return try await repository.fetchMovieDetails(movieID: movieID)
    }
}
