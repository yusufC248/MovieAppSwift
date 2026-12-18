//
//  MovieTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

/// Returns a fixed result for each page number. Pages it has no entry for fail.
private actor StubMovieRepository: MovieRepository {

    private let pages: [Int: Result<MoviePage, AppError>]
    private(set) var requestedPages: [Int] = []

    init(_ pages: [Int: Result<MoviePage, AppError>]) {
        self.pages = pages
    }

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        requestedPages.append(page)
        return try (pages[page] ?? .failure(.notFound)).get()
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        throw .notFound
    }
}

/// Holds each fetch until the test releases it, so in-flight state can be observed.
private actor ControlledMovieRepository: MovieRepository {

    private var pending: [CheckedContinuation<Result<MoviePage, AppError>, Never>] = []
    private(set) var requestedPages: [Int] = []

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        requestedPages.append(page)
        let result = await withCheckedContinuation { pending.append($0) }
        return try result.get()
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        throw .notFound
    }

    func complete(with result: Result<MoviePage, AppError>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().resume(returning: result)
    }

    func waitForCalls(_ count: Int) async {
        while requestedPages.count < count || pending.isEmpty {
            await Task.yield()
        }
    }
}

private func movie(_ id: Int) -> Movie {
    Movie(id: id, title: "Movie \(id)", posterURL: nil, releaseDate: nil, rating: nil)
}

private func page(_ number: Int, ids: ClosedRange<Int>, totalPages: Int) -> MoviePage {
    MoviePage(movies: ids.map(movie), page: number, totalPages: totalPages)
}

private func page(_ number: Int, ids: [Int], totalPages: Int) -> MoviePage {
    MoviePage(movies: ids.map(movie), page: number, totalPages: totalPages)
}

private let sampleJSON = #"""
{
  "page": 1,
  "results": [
    {
      "id": 550,
      "title": "Fight Club",
      "original_title": "Fight Club",
      "poster_path": "/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg",
      "release_date": "1999-10-15",
      "vote_average": 8.4,
      "vote_count": 30000,
      "genre_ids": [18]
    },
    {
      "id": 1,
      "title": "",
      "original_title": "Sin título",
      "poster_path": null,
      "release_date": "",
      "vote_average": 0,
      "vote_count": 0
    }
  ],
  "total_pages": 12,
  "total_results": 230
}
"""#

// MARK: - DTO mapping

struct MovieDTOTests {

    @Test func decodesTMDBDiscoverResponse() throws {
        let response = try URLSessionNetworkClient.makeDecoder()
            .decode(MoviePageDTO.self, from: Data(sampleJSON.utf8))

        #expect(response.page == 1)
        #expect(response.totalPages == 12)
        #expect(response.totalResults == 230)
        #expect(response.results.first == MovieDTO(
            id: 550, title: "Fight Club", originalTitle: "Fight Club",
            posterPath: "/pB8BM7pdSp6B6Ih7QZ4DrQ3PmJK.jpg", releaseDate: "1999-10-15",
            voteAverage: 8.4, voteCount: 30000
        ))
    }

    @Test func mapsCompleteDTOToDomainEntity() throws {
        let dto = MovieDTO(
            id: 550, title: "Fight Club", originalTitle: "Fight Club",
            posterPath: "/poster.jpg", releaseDate: "1999-10-15",
            voteAverage: 8.4, voteCount: 30000
        )

        let movie = dto.toDomain()

        #expect(movie.id == 550)
        #expect(movie.title == "Fight Club")
        #expect(movie.posterURL == URL(string: "https://image.tmdb.org/t/p/w185/poster.jpg"))
        #expect(movie.rating == 8.4)
        let date = try #require(movie.releaseDate)
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        #expect(components == DateComponents(year: 1999, month: 10, day: 15))
    }

    @Test func mapsMissingOptionalFieldsToNil() {
        let dto = MovieDTO(
            id: 1, title: nil, originalTitle: nil, posterPath: nil,
            releaseDate: "", voteAverage: nil, voteCount: nil
        )

        #expect(dto.toDomain() == Movie(id: 1, title: "", posterURL: nil, releaseDate: nil, rating: nil))
    }

    @Test func fallsBackToOriginalTitleWhenTitleIsEmpty() {
        let dto = MovieDTO(
            id: 1, title: " ", originalTitle: "Sin título", posterPath: nil,
            releaseDate: nil, voteAverage: nil, voteCount: nil
        )

        #expect(dto.toDomain().title == "Sin título")
    }

    @Test func hidesRatingWhenNoOneVoted() {
        let dto = MovieDTO(
            id: 1, title: "New", originalTitle: nil, posterPath: nil,
            releaseDate: nil, voteAverage: 0, voteCount: 0
        )

        #expect(dto.toDomain().rating == nil)
    }

    @Test func ignoresMalformedReleaseDate() {
        #expect(MovieDTO.parseReleaseDate("15/10/1999") == nil)
    }

    @Test func mapsPageAndCapsTotalPagesAtTMDBLimit() {
        let dto = MoviePageDTO(page: 3, results: [], totalPages: 40_000, totalResults: 800_000)

        #expect(dto.toDomain() == MoviePage(movies: [], page: 3, totalPages: 500))
    }
}

// MARK: - Data source and repository

struct MovieRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultMovieRepository {
        DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: client))
    }

    @Test func requestsDiscoverEndpointWithGenreAndPage() async throws {
        let client = StubNetworkClient(json: sampleJSON)

        _ = try await makeRepository(client).discoverMovies(genreID: 28, page: 3)

        let endpoints = await client.requestedEndpoints
        #expect(endpoints == [.discoverMovies(genreID: 28, page: 3)])
        let query = Dictionary(uniqueKeysWithValues: try #require(endpoints.first).queryItems.map { ($0.name, $0.value) })
        #expect(endpoints.first?.path == "discover/movie")
        #expect(query["with_genres"] == "28")
        #expect(query["page"] == "3")
        #expect(query["include_adult"] == "false")
    }

    @Test func returnsMappedMoviePage() async throws {
        let page = try await makeRepository(StubNetworkClient(json: sampleJSON)).discoverMovies(genreID: 18, page: 1)

        #expect(page.page == 1)
        #expect(page.totalPages == 12)
        #expect(page.movies.map(\.id) == [550, 1])
        #expect(page.movies.map(\.title) == ["Fight Club", "Sin título"])
    }

    @Test func returnsEmptyPageForEmptyResponse() async throws {
        let json = #"{"page": 1, "results": [], "total_pages": 0, "total_results": 0}"#

        let page = try await makeRepository(StubNetworkClient(json: json)).discoverMovies(genreID: 18, page: 1)

        #expect(page == MoviePage(movies: [], page: 1, totalPages: 0))
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.timeout, .timeout),
        (.unauthorized, .unauthorized),
        (.rateLimited, .rateLimited),
        (.server(statusCode: 503), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).discoverMovies(genreID: 18, page: 1)
        }
    }

    @Test func mapsMalformedResponseToInvalidData() async {
        await #expect(throws: AppError.invalidData) {
            try await makeRepository(StubNetworkClient(json: #"{"genres": []}"#)).discoverMovies(genreID: 18, page: 1)
        }
    }
}

// MARK: - Use case

struct DiscoverMoviesByGenreUseCaseTests {

    @Test func returnsRequestedPage() async throws {
        let repository = StubMovieRepository([2: .success(page(2, ids: 21...40, totalPages: 5))])
        let useCase = DiscoverMoviesByGenreUseCase(repository: repository)

        let result = try await useCase.execute(genreID: 28, page: 2)

        #expect(result == page(2, ids: 21...40, totalPages: 5))
        #expect(await repository.requestedPages == [2])
    }

    @Test func propagatesRepositoryFailure() async {
        let useCase = DiscoverMoviesByGenreUseCase(repository: StubMovieRepository([1: .failure(.server)]))

        await #expect(throws: AppError.server) {
            try await useCase.execute(genreID: 28, page: 1)
        }
    }
}

// MARK: - ViewModel

@MainActor
struct MovieListViewModelTests {

    private func makeViewModel(
        _ repository: any MovieRepository,
        onMovieSelected: @escaping (Movie) -> Void = { _ in }
    ) -> MovieListViewModel {
        MovieListViewModel(
            genreID: 28,
            discoverMovies: DiscoverMoviesByGenreUseCase(repository: repository),
            onMovieSelected: onMovieSelected
        )
    }

    // Initial load

    @Test func startsIdle() {
        let viewModel = makeViewModel(StubMovieRepository([:]))

        #expect(viewModel.state == .idle)
        #expect(viewModel.movies.isEmpty)
    }

    @Test func isLoadingWhileFirstPageIsInFlight() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        #expect(viewModel.state == .loading)

        await repository.complete(with: .success(page(1, ids: 1...3, totalPages: 1)))
        await loading.value
        #expect(viewModel.state == .loaded)
    }

    @Test func showsFirstPageOnSuccess() async {
        let repository = StubMovieRepository([1: .success(page(1, ids: 1...20, totalPages: 3))])
        let viewModel = makeViewModel(repository)

        await viewModel.load()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.movies.map(\.id) == Array(1...20))
        #expect(viewModel.currentPage == 1)
        #expect(viewModel.totalPages == 3)
        #expect(viewModel.hasMorePages)
        #expect(await repository.requestedPages == [1])
    }

    @Test func showsEmptyStateForNoMovies() async {
        let viewModel = makeViewModel(StubMovieRepository([1: .success(page(1, ids: [], totalPages: 0))]))

        await viewModel.load()

        #expect(viewModel.state == .empty)
        #expect(!viewModel.hasMorePages)
    }

    @Test(arguments: [AppError.noConnection, .timeout, .unauthorized, .server, .invalidData])
    func showsErrorStateOnFailure(error: AppError) async {
        let viewModel = makeViewModel(StubMovieRepository([1: .failure(error)]))

        await viewModel.load()

        #expect(viewModel.state == .failed(error))
        #expect(viewModel.movies.isEmpty)
    }

    @Test func retryAfterFailureLoadsFirstPage() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .failure(.noConnection))
        await first.value
        #expect(viewModel.state == .failed(.noConnection))

        let retry = Task { await viewModel.load() }
        await repository.waitForCalls(2)
        await repository.complete(with: .success(page(1, ids: 1...3, totalPages: 1)))
        await retry.value
        #expect(viewModel.state == .loaded)
        #expect(viewModel.movies.map(\.id) == [1, 2, 3])
    }

    @Test func loadIfNeededDoesNotReloadLoadedMovies() async {
        let repository = StubMovieRepository([1: .success(page(1, ids: 1...3, totalPages: 1))])
        let viewModel = makeViewModel(repository)

        await viewModel.loadIfNeeded()
        await viewModel.loadIfNeeded()

        #expect(await repository.requestedPages == [1])
    }

    @Test func cancelledLoadReturnsToIdleInsteadOfError() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        loading.cancel()
        await repository.complete(with: .failure(.unknown))
        await loading.value

        #expect(viewModel.state == .idle)
    }

    // Pagination

    @Test func loadsNextPageAndAppendsMovies() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: 1...20, totalPages: 3)),
            2: .success(page(2, ids: 21...40, totalPages: 3))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.movies.map(\.id) == Array(1...40))
        #expect(viewModel.currentPage == 2)
        #expect(viewModel.paginationState == .idle)
        #expect(await repository.requestedPages == [1, 2])
    }

    @Test func showsLoadingWhileNextPageIsInFlight() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(page(1, ids: 1...20, totalPages: 2)))
        await first.value

        let next = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        #expect(viewModel.paginationState == .loading)
        #expect(viewModel.state == .loaded)

        await repository.complete(with: .success(page(2, ids: 21...25, totalPages: 2)))
        await next.value
        #expect(viewModel.paginationState == .idle)
    }

    @Test func triggersPaginationNearEndOfList() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: 1...20, totalPages: 2)),
            2: .success(page(2, ids: 21...40, totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        // With a threshold of 5, only the last 5 of 20 rows (16 to 20) trigger a load.
        await viewModel.loadMoreIfNeeded(currentMovie: movie(15))
        #expect(await repository.requestedPages == [1])

        await viewModel.loadMoreIfNeeded(currentMovie: movie(16))
        #expect(await repository.requestedPages == [1, 2])
        #expect(viewModel.movies.count == 40)
    }

    @Test func preventsSimultaneousPaginationRequests() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(page(1, ids: 1...20, totalPages: 3)))
        await first.value

        let next = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        await viewModel.loadNextPage()
        await viewModel.loadMoreIfNeeded(currentMovie: movie(20))

        #expect(await repository.requestedPages == [1, 2])

        await repository.complete(with: .success(page(2, ids: 21...40, totalPages: 3)))
        await next.value
    }

    @Test func doesNotPaginateBeforeFirstPageLoads() async {
        let repository = StubMovieRepository([:])
        let viewModel = makeViewModel(repository)

        await viewModel.loadNextPage()

        #expect(await repository.requestedPages.isEmpty)
    }

    @Test func preventsDuplicateMovies() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: [1, 2, 3], totalPages: 2)),
            2: .success(page(2, ids: [3, 4, 2, 5], totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.movies.map(\.id) == [1, 2, 3, 4, 5])
    }

    @Test func skipsPageMadeOnlyOfDuplicates() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: [1, 2], totalPages: 3)),
            2: .success(page(2, ids: [1, 2], totalPages: 3)),
            3: .success(page(3, ids: [3], totalPages: 3))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.movies.map(\.id) == [1, 2, 3])
        #expect(viewModel.currentPage == 3)
        #expect(await repository.requestedPages == [1, 2, 3])
    }

    @Test func stopsAtLastPage() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: 1...20, totalPages: 2)),
            2: .success(page(2, ids: 21...30, totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()
        await viewModel.loadNextPage()
        #expect(!viewModel.hasMorePages)

        await viewModel.loadNextPage()
        await viewModel.loadMoreIfNeeded(currentMovie: movie(30))

        #expect(await repository.requestedPages == [1, 2])
        #expect(viewModel.movies.count == 30)
    }

    @Test func singlePageResultHasNoMorePages() async {
        let repository = StubMovieRepository([1: .success(page(1, ids: 1...5, totalPages: 1))])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(!viewModel.hasMorePages)
        #expect(await repository.requestedPages == [1])
    }

    @Test func paginationFailureKeepsLoadedMovies() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: 1...20, totalPages: 3)),
            2: .failure(.timeout)
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.paginationState == .failed(.timeout))
        #expect(viewModel.movies.count == 20)
        #expect(viewModel.currentPage == 1)
    }

    @Test func scrollingDoesNotAutoRetryFailedPage() async {
        let repository = StubMovieRepository([
            1: .success(page(1, ids: 1...20, totalPages: 3)),
            2: .failure(.timeout)
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()
        await viewModel.loadNextPage()

        await viewModel.loadMoreIfNeeded(currentMovie: movie(20))

        #expect(await repository.requestedPages == [1, 2])
    }

    @Test func retryAfterPaginationFailureLoadsSamePage() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(page(1, ids: 1...20, totalPages: 3)))
        await first.value

        let failing = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        await repository.complete(with: .failure(.noConnection))
        await failing.value
        #expect(viewModel.paginationState == .failed(.noConnection))

        let retry = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(3)
        await repository.complete(with: .success(page(2, ids: 21...40, totalPages: 3)))
        await retry.value

        #expect(await repository.requestedPages == [1, 2, 2])
        #expect(viewModel.paginationState == .idle)
        #expect(viewModel.movies.map(\.id) == Array(1...40))
        #expect(viewModel.currentPage == 2)
    }

    @Test func reloadDropsPageFromEarlierLoad() async {
        let repository = ControlledMovieRepository()
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(page(1, ids: 1...20, totalPages: 3)))
        await first.value

        let stalePage = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        let reload = Task { await viewModel.load() }
        await repository.waitForCalls(3)

        await repository.complete(with: .success(page(2, ids: 21...40, totalPages: 3)))
        await stalePage.value
        await repository.complete(with: .success(page(1, ids: 101...120, totalPages: 3)))
        await reload.value

        #expect(viewModel.movies.map(\.id) == Array(101...120))
        #expect(viewModel.currentPage == 1)
        #expect(viewModel.paginationState == .idle)
    }

    // Selection

    @Test func selectingMovieNotifiesSelectionHandler() {
        var selected: [Movie] = []
        let viewModel = makeViewModel(StubMovieRepository([:])) { selected.append($0) }

        viewModel.select(movie(7))

        #expect(selected == [movie(7)])
    }

    @Test func selectingMovieInAppPushesMovieDetailsRoute() {
        let router = AppRouter()
        let viewModel = makeViewModel(StubMovieRepository([:])) { movie in
            router.push(.movieDetails(movieID: movie.id))
        }

        viewModel.select(movie(550))

        #expect(router.path == [.movieDetails(movieID: 550)])
    }
}
