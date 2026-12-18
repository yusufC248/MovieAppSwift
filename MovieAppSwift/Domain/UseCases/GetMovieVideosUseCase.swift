//
//  GetMovieVideosUseCase.swift
//  MovieAppSwift
//

import Foundation

nonisolated struct GetMovieVideosUseCase: Sendable {

    private let repository: any VideoRepository

    init(repository: any VideoRepository) {
        self.repository = repository
    }

    /// Returns the movie's playable YouTube videos, best trailer first.
    ///
    /// Videos on other sites and videos without a valid YouTube ID are left out.
    /// Order: official trailers, other trailers, teasers, then everything else;
    /// newest first within each group. TMDB movie IDs are positive, so any other
    /// ID fails as `.notFound` without a request.
    func execute(movieID: Int) async throws(AppError) -> [MovieVideo] {
        guard movieID > 0 else { throw .notFound }
        let videos = try await repository.fetchMovieVideos(movieID: movieID)
        return Self.prioritized(videos.filter { $0.youTubeID != nil })
    }

    static func prioritized(_ videos: [MovieVideo]) -> [MovieVideo] {
        // Enumerated so that equal videos keep TMDB's order.
        videos.enumerated().sorted { lhs, rhs in
            let (left, right) = (lhs.element, rhs.element)
            if rank(left) != rank(right) { return rank(left) < rank(right) }
            let leftDate = left.publishedAt ?? .distantPast
            let rightDate = right.publishedAt ?? .distantPast
            if leftDate != rightDate { return leftDate > rightDate }
            return lhs.offset < rhs.offset
        }
        .map(\.element)
    }

    private static func rank(_ video: MovieVideo) -> Int {
        switch (video.isTrailer, video.isOfficial, video.isTeaser) {
        case (true, true, _): 0
        case (true, false, _): 1
        case (false, _, true): 2
        default: 3
        }
    }
}
