//
//  GetMovieGenresUseCase.swift
//  MovieAppSwift
//

import Foundation

nonisolated struct GetMovieGenresUseCase: Sendable {

    private let repository: any GenreRepository

    init(repository: any GenreRepository) {
        self.repository = repository
    }

    /// Returns the official movie genres in alphabetical order.
    func execute() async throws(AppError) -> [Genre] {
        let genres = try await repository.fetchMovieGenres()
        return genres.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}
