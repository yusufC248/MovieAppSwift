//
//  DefaultMovieRepository.swift
//  MovieAppSwift
//

nonisolated struct DefaultMovieRepository: MovieRepository, MovieSearchRepository, ReviewRepository, VideoRepository {

    private let remoteDataSource: MovieRemoteDataSource

    init(remoteDataSource: MovieRemoteDataSource) {
        self.remoteDataSource = remoteDataSource
    }

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        do {
            return try await remoteDataSource.discoverMovies(genreID: genreID, page: page).toDomain()
        } catch {
            throw error.appError
        }
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        do {
            return try await remoteDataSource.fetchMovieDetails(movieID: movieID).toDomain()
        } catch {
            throw error.appError
        }
    }

    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        do {
            return try await remoteDataSource.fetchMovieReviews(movieID: movieID, page: page).toDomain()
        } catch {
            throw error.appError
        }
    }

    func fetchMovieVideos(movieID: Int) async throws(AppError) -> [MovieVideo] {
        do {
            return try await remoteDataSource.fetchMovieVideos(movieID: movieID).map { $0.toDomain() }
        } catch {
            throw error.appError
        }
    }

    func searchMovies(query: String, page: Int) async throws(AppError) -> MoviePage {
        do {
            return try await remoteDataSource.searchMovies(query: query, page: page).toDomain()
        } catch {
            throw error.appError
        }
    }
}
