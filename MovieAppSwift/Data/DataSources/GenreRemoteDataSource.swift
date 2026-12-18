//
//  GenreRemoteDataSource.swift
//  MovieAppSwift
//

nonisolated struct GenreRemoteDataSource: Sendable {

    private let client: any NetworkClient

    init(client: any NetworkClient) {
        self.client = client
    }

    func fetchMovieGenres() async throws(NetworkError) -> [GenreDTO] {
        try await client.get(.movieGenres, as: GenreListResponseDTO.self).genres
    }
}
