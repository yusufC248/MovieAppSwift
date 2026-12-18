//
//  DefaultGenreRepository.swift
//  MovieAppSwift
//

nonisolated struct DefaultGenreRepository: GenreRepository {

    private let remoteDataSource: GenreRemoteDataSource

    init(remoteDataSource: GenreRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
    }

    func fetchMovieGenres() async throws(AppError) -> [Genre] {
        do {
            return try await remoteDataSource.fetchMovieGenres().map { $0.toDomain() }
        } catch {
            throw error.appError
        }
    }
}
