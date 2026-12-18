//
//  MovieTrailersViewModel.swift
//  MovieAppSwift
//

import Foundation
import Observation

@Observable
final class MovieTrailersViewModel {

    enum State: Equatable {
        case idle
        case loading
        /// Playable YouTube videos, best trailer first.
        case loaded([MovieVideo])
        /// The movie has no playable YouTube video.
        case empty
        case failed(AppError)
    }

    private(set) var state: State = .idle

    var hasVideos: Bool {
        if case .loaded = state { true } else { false }
    }
    /// A video the user picked that could not be opened. The view shows an alert while it is set.
    var unavailableVideo: MovieVideo?

    private let movieID: Int
    private let getMovieVideos: GetMovieVideosUseCase
    private let openURL: (URL) async -> Bool

    /// - Parameter openURL: Opens a link and reports whether the system accepted it.
    init(movieID: Int, getMovieVideos: GetMovieVideosUseCase, openURL: @escaping (URL) async -> Bool) {
        self.movieID = movieID
        self.getMovieVideos = getMovieVideos
        self.openURL = openURL
    }

    /// Loads once. Later calls, such as the view reappearing, keep the current state.
    func loadIfNeeded() async {
        guard state == .idle else { return }
        await load()
    }

    func load() async {
        guard state != .loading else { return }
        state = .loading

        do {
            let videos = try await getMovieVideos.execute(movieID: movieID)
            state = videos.isEmpty ? .empty : .loaded(videos)
        } catch {
            // A cancelled load (the view went away) is not a user-facing error.
            state = Task.isCancelled ? .idle : .failed(error)
        }
    }

    /// Opens the video on YouTube. Flags it as unavailable when it has no valid
    /// YouTube link or the system refuses to open the link.
    func select(_ video: MovieVideo) async {
        guard let url = video.youTubeURL else {
            unavailableVideo = video
            return
        }
        if await !openURL(url) {
            unavailableVideo = video
        }
    }
}
