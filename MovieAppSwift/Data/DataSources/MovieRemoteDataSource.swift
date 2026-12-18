//
//  MovieRemoteDataSource.swift
//  MovieAppSwift
//

nonisolated struct MovieRemoteDataSource: Sendable {

    private let client: any NetworkClient

    init(client: any NetworkClient) {
        self.client = client
    }

    func discoverMovies(genreID: Int, page: Int) async throws(NetworkError) -> MoviePageDTO {
        try await client.get(.discoverMovies(genreID: genreID, page: page), as: MoviePageDTO.self)
    }

    func fetchMovieDetails(movieID: Int) async throws(NetworkError) -> MovieDetailsDTO {
        try await client.get(.movieDetails(movieID: movieID), as: MovieDetailsDTO.self)
    }

    func fetchMovieReviews(movieID: Int, page: Int) async throws(NetworkError) -> ReviewPageDTO {
        try await client.get(.movieReviews(movieID: movieID, page: page), as: ReviewPageDTO.self)
    }

    func fetchMovieVideos(movieID: Int) async throws(NetworkError) -> [MovieVideoDTO] {
        try await client.get(.movieVideos(movieID: movieID), as: MovieVideoListDTO.self).results
    }

    func searchMovies(query: String, page: Int) async throws(NetworkError) -> MoviePageDTO {
        try await client.get(.searchMovies(query: query, page: page), as: MoviePageDTO.self)
    }
}
