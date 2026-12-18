//
//  MovieReviewsViewModel.swift
//  MovieAppSwift
//

import Observation

@Observable
final class MovieReviewsViewModel {

    /// State of the first page. Later pages report through `paginationState`.
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(AppError)
    }

    /// Start loading the next page when a review this close to the end appears.
    static let prefetchThreshold = 3

    private(set) var state: State = .idle
    private(set) var reviews: [Review] = []
    private(set) var paginationState: PaginationState = .idle
    private(set) var currentPage = 0
    private(set) var totalPages = 0

    var hasMorePages: Bool { currentPage < totalPages }

    private let movieID: Int
    private let getMovieReviews: GetMovieReviewsUseCase

    private var reviewIDs: Set<String> = []
    /// Bumped by every first-page load, so a page request from an earlier load is dropped.
    private var generation = 0

    init(movieID: Int, getMovieReviews: GetMovieReviewsUseCase) {
        self.movieID = movieID
        self.getMovieReviews = getMovieReviews
    }

    /// Loads once. Later calls, such as the view reappearing, keep the current list.
    func loadIfNeeded() async {
        guard state == .idle else { return }
        await load()
    }

    /// Loads the first page, replacing any reviews already shown.
    func load() async {
        guard state != .loading else { return }
        generation += 1
        let loadGeneration = generation
        state = .loading
        paginationState = .idle

        do {
            let page = try await getMovieReviews.execute(movieID: movieID, page: 1)
            guard loadGeneration == generation else { return }
            reviews = []
            reviewIDs = []
            append(page, number: 1)
            state = reviews.isEmpty ? .empty : .loaded
        } catch {
            guard loadGeneration == generation else { return }
            // A cancelled load (the view went away) is not a user-facing error.
            state = Task.isCancelled ? .idle : .failed(error)
        }
    }

    /// Called as each review appears. Loads the next page once the review is near the end.
    /// Does not retry a failed page by itself: the user retries from the footer.
    func loadMoreIfNeeded(currentReview review: Review) async {
        guard paginationState == .idle,
              let index = reviews.lastIndex(where: { $0.id == review.id }),
              index >= reviews.count - Self.prefetchThreshold else { return }
        await loadNextPage()
    }

    /// Loads the next page. Also retries after a pagination failure.
    func loadNextPage() async {
        guard state == .loaded, paginationState != .loading, hasMorePages else { return }
        let loadGeneration = generation
        paginationState = .loading

        do {
            // A page made only of reviews already shown adds no rows, so nothing on
            // screen would ask for more: keep going until something new arrives.
            var added = 0
            repeat {
                let number = currentPage + 1
                let page = try await getMovieReviews.execute(movieID: movieID, page: number)
                guard loadGeneration == generation else { return }
                added = append(page, number: number)
            } while added == 0 && hasMorePages
            paginationState = .idle
        } catch {
            guard loadGeneration == generation else { return }
            paginationState = Task.isCancelled ? .idle : .failed(error)
        }
    }

    /// Appends the reviews not already listed and returns how many were added.
    @discardableResult
    private func append(_ page: ReviewPage, number: Int) -> Int {
        let newReviews = page.reviews.filter { reviewIDs.insert($0.id).inserted }
        reviews.append(contentsOf: newReviews)
        currentPage = number
        totalPages = page.totalPages
        return newReviews.count
    }
}
