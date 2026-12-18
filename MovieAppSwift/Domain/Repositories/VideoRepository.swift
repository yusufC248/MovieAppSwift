//
//  VideoRepository.swift
//  MovieAppSwift
//

nonisolated protocol VideoRepository: Sendable {
    /// Returns every video TMDB lists for the movie, on any site.
    func fetchMovieVideos(movieID: Int) async throws(AppError) -> [MovieVideo]
}
