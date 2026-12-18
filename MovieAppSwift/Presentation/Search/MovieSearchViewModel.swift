//
//  MovieSearchViewModel.swift
//  MovieAppSwift
//

import Observation

@Observable
final class MovieSearchViewModel {

    enum State: Equatable {
        /// No search yet, or the query is blank.
        case idle
        case loading
        case loaded
        /// The search finished with no matches.
        case empty
        case failed(AppError)
    }

    /// Start loading the next page when a row this close to the end appears.
    static let prefetchThreshold = 5

    private(set) var state: State = .idle
    private(set) var movies: [Movie] = []
    private(set) var paginationState: PaginationState = .idle
    /// The query the current results belong to, without surrounding spaces.
    private(set) var query = ""
    private(set) var currentPage = 0
    private(set) var totalPages = 0

    var hasMorePages: Bool { currentPage < totalPages }

    private let searchMovies: SearchMoviesUseCase
    private let debounce: Duration
    private let onMovieSelected: (Movie) -> Void

    private var movieIDs: Set<Int> = []
    /// Bumped by every new search, so results for an earlier query are dropped.
    private var generation = 0

    /// - Parameter debounce: How long typing must pause before a search is sent.
    init(
        searchMovies: SearchMoviesUseCase,
        debounce: Duration = .milliseconds(400),
        onMovieSelected: @escaping (Movie) -> Void
    ) {
        self.searchMovies = searchMovies
        self.debounce = debounce
        self.onMovieSelected = onMovieSelected
    }

    /// Searches for `text` after the debounce delay. Call it on every change of the
    /// search field from a task that is cancelled when the text changes again: a
    /// cancelled call sends nothing. A blank query clears the results.
    func search(_ text: String) async {
        let newQuery = SearchMoviesUseCase.normalized(text)
        guard newQuery != query || state == .idle || isFailed else { return }

        generation += 1
        let searchGeneration = generation
        query = newQuery
        reset()

        guard !newQuery.isEmpty else {
            state = .idle
            return
        }

        state = .loading
        do {
            try await Task.sleep(for: debounce)
        } catch {
            cancelSearch(searchGeneration)
            return
        }

        do {
            let page = try await searchMovies.execute(query: newQuery, page: 1)
            guard searchGeneration == generation else { return }
            append(page, number: 1)
            state = movies.isEmpty ? .empty : .loaded
        } catch {
            guard searchGeneration == generation else { return }
            if Task.isCancelled {
                cancelSearch(searchGeneration)
            } else {
                state = .failed(error)
            }
        }
    }

    /// A search was cancelled: by newer text, or by the screen going away. If no newer
    /// search has started, forget the query so the same text searches again next time.
    private func cancelSearch(_ searchGeneration: Int) {
        guard searchGeneration == generation else { return }
        query = ""
        state = .idle
    }

    /// Runs the current query again, such as after a failure.
    func retry() async {
        let current = query
        query = ""
        state = .idle
        await search(current)
    }

    /// Called as each result appears. Loads the next page once the row is near the end.
    /// Does not retry a failed page by itself: the user retries from the footer.
    func loadMoreIfNeeded(currentMovie movie: Movie) async {
        guard paginationState == .idle,
              let index = movies.lastIndex(where: { $0.id == movie.id }),
              index >= movies.count - Self.prefetchThreshold else { return }
        await loadNextPage()
    }

    /// Loads the next page of results. Also retries after a pagination failure.
    func loadNextPage() async {
        guard state == .loaded, paginationState != .loading, hasMorePages else { return }
        let searchGeneration = generation
        paginationState = .loading

        do {
            // A page made only of movies already shown adds no rows, so nothing on
            // screen would ask for more: keep going until something new arrives.
            var added = 0
            repeat {
                let number = currentPage + 1
                let page = try await searchMovies.execute(query: query, page: number)
                guard searchGeneration == generation else { return }
                added = append(page, number: number)
            } while added == 0 && hasMorePages
            paginationState = .idle
        } catch {
            guard searchGeneration == generation else { return }
            paginationState = Task.isCancelled ? .idle : .failed(error)
        }
    }

    func select(_ movie: Movie) {
        onMovieSelected(movie)
    }

    private var isFailed: Bool {
        if case .failed = state { true } else { false }
    }

    private func reset() {
        movies = []
        movieIDs = []
        currentPage = 0
        totalPages = 0
        paginationState = .idle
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
