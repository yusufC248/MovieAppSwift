//
//  SearchTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

/// Answers from a table keyed by query and page. Missing entries fail with `.notFound`.
private actor StubSearchRepository: MovieSearchRepository {

    struct Key: Hashable {
        let query: String
        let page: Int
    }

    private let pages: [Key: Result<MoviePage, AppError>]
    private(set) var requests: [Key] = []

    init(_ pages: [Key: Result<MoviePage, AppError>] = [:]) {
        self.pages = pages
    }

    func searchMovies(query: String, page: Int) async throws(AppError) -> MoviePage {
        let key = Key(query: query, page: page)
        requests.append(key)
        return try (pages[key] ?? .failure(.notFound)).get()
    }
}

/// Holds each search until the test releases it, so in-flight state can be observed.
private actor ControlledSearchRepository: MovieSearchRepository {

    private var pending: [CheckedContinuation<Result<MoviePage, AppError>, Never>] = []
    private(set) var queries: [String] = []

    func searchMovies(query: String, page: Int) async throws(AppError) -> MoviePage {
        queries.append(query)
        let result = await withCheckedContinuation { pending.append($0) }
        return try result.get()
    }

    func complete(with result: Result<MoviePage, AppError>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().resume(returning: result)
    }

    func waitForCalls(_ count: Int) async {
        while queries.count < count || pending.isEmpty {
            await Task.yield()
        }
    }
}

private func movie(_ id: Int) -> Movie {
    Movie(id: id, title: "Movie \(id)", posterURL: nil, releaseDate: nil, rating: nil)
}

private func page(_ number: Int, ids: [Int], totalPages: Int) -> MoviePage {
    MoviePage(movies: ids.map(movie), page: number, totalPages: totalPages)
}

private func page(_ number: Int, ids: ClosedRange<Int>, totalPages: Int) -> MoviePage {
    page(number, ids: Array(ids), totalPages: totalPages)
}

private let searchJSON = #"""
{
  "page": 1,
  "results": [
    { "id": 603, "title": "The Matrix", "poster_path": "/matrix.jpg", "release_date": "1999-03-31", "vote_average": 8.2, "vote_count": 25000 }
  ],
  "total_pages": 1,
  "total_results": 1
}
"""#

// MARK: - Endpoint, data source and repository

struct MovieSearchRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultMovieRepository {
        DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: client))
    }

    @Test func requestsSearchEndpointWithQueryAndPage() async throws {
        let client = StubNetworkClient(json: searchJSON)

        _ = try await makeRepository(client).searchMovies(query: "the matrix", page: 2)

        #expect(await client.requestedEndpoints == [.searchMovies(query: "the matrix", page: 2)])
        let endpoint = try #require(await client.requestedEndpoints.first)
        #expect(endpoint.path == "search/movie")
        #expect(endpoint.queryItems.contains(URLQueryItem(name: "query", value: "the matrix")))
        #expect(endpoint.queryItems.contains(URLQueryItem(name: "page", value: "2")))
        #expect(endpoint.queryItems.contains(URLQueryItem(name: "include_adult", value: "false")))
    }

    @Test func encodesSpecialCharactersInQuery() throws {
        let client = URLSessionNetworkClient(configuration: NetworkConfiguration(
            baseURL: URL(string: "https://api.themoviedb.org/3")!, accessToken: "token"
        ))

        let request = try client.makeRequest(for: .searchMovies(query: "Tom & Jerry+", page: 1))

        #expect(request.url?.absoluteString.contains("query=Tom%20%26%20Jerry%2B") == true)
    }

    @Test func returnsMappedResults() async throws {
        let page = try await makeRepository(StubNetworkClient(json: searchJSON)).searchMovies(query: "matrix", page: 1)

        #expect(page.movies.map(\.id) == [603])
        #expect(page.movies.first?.title == "The Matrix")
        #expect(page.totalPages == 1)
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.rateLimited, .rateLimited),
        (.server(statusCode: 500), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).searchMovies(query: "x", page: 1)
        }
    }
}

// MARK: - Use case

struct SearchMoviesUseCaseTests {

    @Test func trimsQueryBeforeSearching() async throws {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [603], totalPages: 1))])

        let result = try await SearchMoviesUseCase(repository: repository).execute(query: "  matrix \n", page: 1)

        #expect(result.movies.map(\.id) == [603])
        #expect(await repository.requests == [.init(query: "matrix", page: 1)])
    }

    @Test(arguments: ["", "   ", "\n\t"])
    func blankQueryReturnsNothingWithoutRequest(query: String) async throws {
        let repository = StubSearchRepository()

        let result = try await SearchMoviesUseCase(repository: repository).execute(query: query, page: 1)

        #expect(result.movies.isEmpty)
        #expect(result.totalPages == 0)
        #expect(await repository.requests.isEmpty)
    }

    @Test func propagatesRepositoryFailure() async {
        let repository = StubSearchRepository([.init(query: "x", page: 1): .failure(.timeout)])

        await #expect(throws: AppError.timeout) {
            try await SearchMoviesUseCase(repository: repository).execute(query: "x", page: 1)
        }
    }
}

// MARK: - Genre search

@MainActor
struct GenreSearchTests {

    private struct Repository: GenreRepository {
        func fetchMovieGenres() async throws(AppError) -> [Genre] {
            [Genre(id: 28, name: "Action"), Genre(id: 12, name: "Adventure"), Genre(id: 10770, name: "TV Movie"),
             Genre(id: 99, name: "Documentary"), Genre(id: 1, name: "Ciência")]
        }
    }

    private func loadedViewModel() async -> GenreViewModel {
        let viewModel = GenreViewModel(getMovieGenres: GetMovieGenresUseCase(repository: Repository()), onGenreSelected: { _ in })
        await viewModel.load()
        return viewModel
    }

    @Test func blankQueryMatchesEveryGenre() async {
        let viewModel = await loadedViewModel()

        #expect(viewModel.genres(matching: "  ").count == 5)
    }

    @Test func matchesPartOfNameIgnoringCase() async {
        let viewModel = await loadedViewModel()

        #expect(viewModel.genres(matching: "AD").map(\.name) == ["Adventure"])
        #expect(viewModel.genres(matching: "mov").map(\.name) == ["TV Movie"])
    }

    @Test func ignoresAccentsAndSurroundingSpaces() async {
        let viewModel = await loadedViewModel()

        #expect(viewModel.genres(matching: " ciencia ").map(\.name) == ["Ciência"])
    }

    @Test func returnsNothingForNoMatch() async {
        let viewModel = await loadedViewModel()

        #expect(viewModel.genres(matching: "western").isEmpty)
    }

    @Test func returnsNothingBeforeGenresLoad() {
        let viewModel = GenreViewModel(getMovieGenres: GetMovieGenresUseCase(repository: Repository()), onGenreSelected: { _ in })

        #expect(viewModel.genres(matching: "a").isEmpty)
    }
}

// MARK: - Movie search ViewModel

@MainActor
struct MovieSearchViewModelTests {

    private func makeViewModel(
        _ repository: any MovieSearchRepository,
        debounce: Duration = .zero,
        onMovieSelected: @escaping (Movie) -> Void = { _ in }
    ) -> MovieSearchViewModel {
        MovieSearchViewModel(
            searchMovies: SearchMoviesUseCase(repository: repository),
            debounce: debounce,
            onMovieSelected: onMovieSelected
        )
    }

    @Test func startsIdle() {
        let viewModel = makeViewModel(StubSearchRepository())

        #expect(viewModel.state == .idle)
        #expect(viewModel.movies.isEmpty)
    }

    @Test func showsResults() async {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: 1...20, totalPages: 2))])
        let viewModel = makeViewModel(repository)

        await viewModel.search(" matrix ")

        #expect(viewModel.state == .loaded)
        #expect(viewModel.query == "matrix")
        #expect(viewModel.movies.count == 20)
        #expect(viewModel.hasMorePages)
    }

    @Test func isLoadingWhileSearchIsInFlight() async {
        let repository = ControlledSearchRepository()
        let viewModel = makeViewModel(repository)

        let searching = Task { await viewModel.search("matrix") }
        await repository.waitForCalls(1)
        #expect(viewModel.state == .loading)

        await repository.complete(with: .success(page(1, ids: [1], totalPages: 1)))
        await searching.value
        #expect(viewModel.state == .loaded)
    }

    @Test func showsEmptyStateForNoMatches() async {
        let repository = StubSearchRepository([.init(query: "zzzz", page: 1): .success(page(1, ids: [], totalPages: 0))])
        let viewModel = makeViewModel(repository)

        await viewModel.search("zzzz")

        #expect(viewModel.state == .empty)
    }

    @Test(arguments: [AppError.noConnection, .rateLimited, .server])
    func showsErrorStateOnFailure(error: AppError) async {
        let viewModel = makeViewModel(StubSearchRepository([.init(query: "x", page: 1): .failure(error)]))

        await viewModel.search("x")

        #expect(viewModel.state == .failed(error))
    }

    @Test func blankQueryClearsResultsWithoutRequest() async {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [1, 2], totalPages: 1))])
        let viewModel = makeViewModel(repository)
        await viewModel.search("matrix")

        await viewModel.search("   ")

        #expect(viewModel.state == .idle)
        #expect(viewModel.movies.isEmpty)
        #expect(await repository.requests.count == 1)
    }

    @Test func sameQueryDoesNotSearchAgain() async {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [1], totalPages: 1))])
        let viewModel = makeViewModel(repository)

        await viewModel.search("matrix")
        await viewModel.search("matrix ")

        #expect(await repository.requests.count == 1)
    }

    @Test func retryAfterFailureSearchesAgain() async {
        let repository = ControlledSearchRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.search("matrix") }
        await repository.waitForCalls(1)
        await repository.complete(with: .failure(.noConnection))
        await first.value
        #expect(viewModel.state == .failed(.noConnection))

        let retry = Task { await viewModel.retry() }
        await repository.waitForCalls(2)
        await repository.complete(with: .success(page(1, ids: [1], totalPages: 1)))
        await retry.value

        #expect(viewModel.state == .loaded)
        #expect(await repository.queries == ["matrix", "matrix"])
    }

    @Test func typingDuringDebounceSendsOnlyLatestQuery() async {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [1], totalPages: 1))])
        let viewModel = makeViewModel(repository, debounce: .seconds(10))

        // The view cancels the previous task whenever the text changes.
        let stale = Task { await viewModel.search("mat") }
        await Task.yield()
        stale.cancel()
        await stale.value

        let latest = Task { await viewModel.search("matrix") }
        latest.cancel()
        await latest.value
        #expect(await repository.requests.isEmpty)

        let fast = makeViewModel(repository)
        await fast.search("matrix")
        #expect(await repository.requests == [.init(query: "matrix", page: 1)])
    }

    @Test func cancelledSearchRunsAgainForSameText() async {
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [1], totalPages: 1))])
        let viewModel = makeViewModel(repository, debounce: .seconds(10))

        // The screen went away while waiting out the debounce.
        let interrupted = Task { await viewModel.search("matrix") }
        await Task.yield()
        interrupted.cancel()
        await interrupted.value
        #expect(viewModel.state == .idle)

        let fast = makeViewModel(repository)
        await fast.search("matrix")
        #expect(fast.state == .loaded)
    }

    @Test func dropsResultsOfEarlierQuery() async {
        let repository = ControlledSearchRepository()
        let viewModel = makeViewModel(repository)

        let old = Task { await viewModel.search("mat") }
        await repository.waitForCalls(1)
        let new = Task { await viewModel.search("matrix") }
        await repository.waitForCalls(2)

        await repository.complete(with: .success(page(1, ids: [100, 101], totalPages: 1)))
        await old.value
        await repository.complete(with: .success(page(1, ids: [1], totalPages: 1)))
        await new.value

        #expect(viewModel.query == "matrix")
        #expect(viewModel.movies.map(\.id) == [1])
    }

    // Pagination

    @Test func loadsNextPageOfResults() async {
        let repository = StubSearchRepository([
            .init(query: "star", page: 1): .success(page(1, ids: 1...20, totalPages: 2)),
            .init(query: "star", page: 2): .success(page(2, ids: [19, 20, 21, 22], totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.search("star")

        await viewModel.loadMoreIfNeeded(currentMovie: movie(20))

        #expect(viewModel.movies.map(\.id) == Array(1...22))
        #expect(!viewModel.hasMorePages)
    }

    @Test func paginationFailureKeepsResultsAndRetries() async {
        let repository = ControlledSearchRepository()
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.search("star") }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(page(1, ids: 1...20, totalPages: 2)))
        await first.value

        let failing = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        await viewModel.loadNextPage()
        await repository.complete(with: .failure(.timeout))
        await failing.value
        #expect(viewModel.paginationState == .failed(.timeout))
        #expect(viewModel.movies.count == 20)

        let retry = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(3)
        await repository.complete(with: .success(page(2, ids: 21...25, totalPages: 2)))
        await retry.value
        #expect(viewModel.paginationState == .idle)
        #expect(viewModel.movies.count == 25)
    }

    @Test func newQueryResetsPagination() async {
        let repository = StubSearchRepository([
            .init(query: "star", page: 1): .success(page(1, ids: 1...20, totalPages: 5)),
            .init(query: "moon", page: 1): .success(page(1, ids: [500], totalPages: 1))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.search("star")

        await viewModel.search("moon")

        #expect(viewModel.movies.map(\.id) == [500])
        #expect(viewModel.currentPage == 1)
        #expect(!viewModel.hasMorePages)
    }

    // Selection

    @Test func selectingResultOpensMovieDetails() async {
        let router = AppRouter()
        let repository = StubSearchRepository([.init(query: "matrix", page: 1): .success(page(1, ids: [603], totalPages: 1))])
        let viewModel = makeViewModel(repository) { router.push(.movieDetails(movieID: $0.id)) }
        await viewModel.search("matrix")

        viewModel.select(viewModel.movies[0])

        #expect(router.path == [.movieDetails(movieID: 603)])
    }
}

// MARK: - Search through the app's wiring

@MainActor
struct SearchIntegrationTests {

    @Test func searchingAndSelectingMovieOpensDetails() async throws {
        let client = RoutingStubNetworkClient()
        await client.respond(to: .init("search/movie", page: 1), json: searchJSON)
        await client.respond(to: .init("movie/603"), json: #"{ "id": 603, "title": "The Matrix" }"#)
        let root = CompositionRoot(networkClient: client, openURL: { _ in true })

        let search = try #require(root.makeMovieSearchViewModel())
        await search.search("matrix")
        search.select(search.movies[0])
        #expect(root.router.path == [.movieDetails(movieID: 603)])

        let details = try #require(root.makeMovieDetailsViewModel(movieID: 603))
        await details.load()
        guard case .loaded(let movie) = details.state else {
            Issue.record("Expected loaded details, got \(details.state)")
            return
        }
        #expect(movie.title == "The Matrix")
    }
}
