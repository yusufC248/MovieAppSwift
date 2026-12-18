//
//  MovieDetailsViewModel.swift
//  MovieAppSwift
//

import Observation

@Observable
final class MovieDetailsViewModel {

    enum State: Equatable {
        case idle
        case loading
        case loaded(MovieDetails)
        case failed(AppError)
    }

    private(set) var state: State = .idle

    private let movieID: Int
    private let getMovieDetails: GetMovieDetailsUseCase
    private let onShowReviews: (MovieDetails) -> Void
    private let onShowTrailers: (MovieDetails) -> Void

    init(
        movieID: Int,
        getMovieDetails: GetMovieDetailsUseCase,
        onShowReviews: @escaping (MovieDetails) -> Void = { _ in },
        onShowTrailers: @escaping (MovieDetails) -> Void = { _ in }
    ) {
        self.movieID = movieID
        self.getMovieDetails = getMovieDetails
        self.onShowReviews = onShowReviews
        self.onShowTrailers = onShowTrailers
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
            state = .loaded(try await getMovieDetails.execute(movieID: movieID))
        } catch {
            // A cancelled load (the view went away) is not a user-facing error.
            state = Task.isCancelled ? .idle : .failed(error)
        }
    }

    /// Opens the reviews of the loaded movie. Does nothing before the details load.
    func showReviews() {
        guard case .loaded(let details) = state else { return }
        onShowReviews(details)
    }

    /// Opens the trailers of the loaded movie. Does nothing before the details load.
    func showTrailers() {
        guard case .loaded(let details) = state else { return }
        onShowTrailers(details)
    }
}
