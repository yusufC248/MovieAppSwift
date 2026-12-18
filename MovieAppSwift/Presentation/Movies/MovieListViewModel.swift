//
//  MovieListViewModel.swift
//  MovieAppSwift
//

import Observation

@Observable
final class MovieListViewModel {

    /// State of the first page. Later pages report through `paginationState`.
    enum State: Equatable {
        case idle
        case loading
        case loaded
        case empty
        case failed(AppError)
    }

    /// Start loading the next page when a row this close to the end appears.
    static let prefetchThreshold = 5

    private(set) var state: State = .idle
    private(set) var movies: [Movie] = []
    private(set) var paginationState: PaginationState = .idle
    private(set) var currentPage = 0
    private(set) var totalPages = 0

    var hasMorePages: Bool { currentPage < totalPages }

    private let genreID: Int
    private let discoverMovies: DiscoverMoviesByGenreUseCase
    private let onMovieSelected: (Movie) -> Void

    private var movieIDs: Set<Int> = []
    /// Bumped by every first-page load, so a page request from an earlier load is dropped.
    private var generation = 0

    init(
        genreID: Int,
        discoverMovies: DiscoverMoviesByGenreUseCase,
        onMovieSelected: @escaping (Movie) -> Void
    ) {
        self.genreID = genreID
        self.discoverMovies = discoverMovies
        self.onMovieSelected = onMovieSelected
    }

    /// Loads once. Later calls, such as the view reappearing, keep the current list.
    func loadIfNeeded() async {
        guard state == .idle else { return }
        await load()
    }

    /// Loads the first page, replacing any movies already shown.
    func load() async {
        guard state != .loading else { return }
        generation += 1
        let loadGeneration = generation
        state = .loading
        paginationState = .idle

        do {
            let page = try await discoverMovies.execute(genreID: genreID, page: 1)
            guard loadGeneration == generation else { return }
            movies = []
            movieIDs = []
            append(page, number: 1)
            state = movies.isEmpty ? .empty : .loaded
        } catch {
            guard loadGeneration == generation else { return }
            // A cancelled load (the view went away) is not a user-facing error.
            state = Task.isCancelled ? .idle : .failed(error)
        }
    }

    /// Called as each row appears. Loads the next page once the row is near the end.
    /// Does not retry a failed page by itself: the user retries from the footer.
    func loadMoreIfNeeded(currentMovie movie: Movie) async {
        guard paginationState == .idle,
              let index = movies.lastIndex(where: { $0.id == movie.id }),
              index >= movies.count - Self.prefetchThreshold else { return }
        await loadNextPage()
    }

    /// Loads the next page. Also retries after a pagination failure.
    func loadNextPage() async {
        guard state == .loaded, paginationState != .loading, hasMorePages else { return }
        let loadGeneration = generation
        paginationState = .loading

        do {
            // A page made only of movies already shown adds no rows, so nothing on
            // screen would ask for more: keep going until something new arrives.
            var added = 0
            repeat {
                let number = currentPage + 1
                let page = try await discoverMovies.execute(genreID: genreID, page: number)
                guard loadGeneration == generation else { return }
                added = append(page, number: number)
            } while added == 0 && hasMorePages
            paginationState = .idle
        } catch {
            guard loadGeneration == generation else { return }
            paginationState = Task.isCancelled ? .idle : .failed(error)
        }
    }

    func select(_ movie: Movie) {
        onMovieSelected(movie)
    }

    /// Appends the movies not already listed and returns how many were added.
    @discardableResult
    private func append(_ page: MoviePage, number: Int) -> Int {
        let newMovies = page.movies.filter { movieIDs.insert($0.id).inserted }
        movies.append(contentsOf: newMovies)
        currentPage = number
        totalPages = page.totalPages
        return newMovies.count
    }
}
