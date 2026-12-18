//
//  MovieReviewsTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

/// Returns a fixed result for each page number. Pages it has no entry for fail.
private actor StubReviewRepository: ReviewRepository {

    private let pages: [Int: Result<ReviewPage, AppError>]
    private(set) var requestedPages: [Int] = []

    init(_ pages: [Int: Result<ReviewPage, AppError>]) {
        self.pages = pages
    }

    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        requestedPages.append(page)
        return try (pages[page] ?? .failure(.notFound)).get()
    }
}

/// Holds each fetch until the test releases it, so in-flight state can be observed.
private actor ControlledReviewRepository: ReviewRepository {

    private var pending: [CheckedContinuation<Result<ReviewPage, AppError>, Never>] = []
    private(set) var requestedPages: [Int] = []

    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        requestedPages.append(page)
        let result = await withCheckedContinuation { pending.append($0) }
        return try result.get()
    }

    func complete(with result: Result<ReviewPage, AppError>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().resume(returning: result)
    }

    func waitForCalls(_ count: Int) async {
        while requestedPages.count < count || pending.isEmpty {
            await Task.yield()
        }
    }
}

private func review(_ id: Int) -> Review {
    Review(id: "r\(id)", author: "Author \(id)", content: "Review \(id)", rating: nil, createdAt: nil)
}

private func page(_ number: Int, ids: [Int], totalPages: Int) -> ReviewPage {
    ReviewPage(reviews: ids.map(review), page: number, totalPages: totalPages)
}

private func page(_ number: Int, ids: ClosedRange<Int>, totalPages: Int) -> ReviewPage {
    page(number, ids: Array(ids), totalPages: totalPages)
}

private let sampleJSON = #"""
{
  "id": 550,
  "page": 1,
  "results": [
    {
      "author": "Goddard",
      "author_details": { "name": "", "username": "Goddard", "avatar_path": null, "rating": 9.0 },
      "content": "Pretty awesome movie.",
      "created_at": "2018-06-09T17:51:53.359Z",
      "id": "5b1c13b9c3a36848f2026384",
      "updated_at": "2021-06-23T15:58:09.421Z",
      "url": "https://www.themoviedb.org/review/5b1c13b9c3a36848f2026384"
    },
    {
      "author": "",
      "author_details": { "name": null, "username": "anon42", "rating": null },
      "content": "  ",
      "created_at": "not a date",
      "id": "abc"
    }
  ],
  "total_pages": 4,
  "total_results": 61
}
"""#

private func decodePage(_ json: String) throws -> ReviewPageDTO {
    try URLSessionNetworkClient.makeDecoder().decode(ReviewPageDTO.self, from: Data(json.utf8))
}

// MARK: - DTO mapping

struct ReviewDTOTests {

    @Test func decodesTMDBReviewsResponse() throws {
        let response = try decodePage(sampleJSON)

        #expect(response.page == 1)
        #expect(response.totalPages == 4)
        #expect(response.totalResults == 61)
        #expect(response.results.count == 2)
        #expect(response.results.first?.authorDetails?.rating == 9.0)
    }

    @Test func mapsCompleteReviewToDomainEntity() throws {
        let review = try #require(try decodePage(sampleJSON).results.first).toDomain()

        #expect(review.id == "5b1c13b9c3a36848f2026384")
        #expect(review.author == "Goddard")
        #expect(review.content == "Pretty awesome movie.")
        #expect(review.rating == 9.0)
        let createdAt = try #require(review.createdAt)
        #expect(abs(createdAt.timeIntervalSince1970 - 1_528_566_713.359) < 0.001)
    }

    @Test func mapsMissingOptionalInformation() throws {
        let review = try decodePage(sampleJSON).results[1].toDomain()

        #expect(review.author == "anon42")
        #expect(review.content == nil)
        #expect(review.rating == nil)
        #expect(review.createdAt == nil)
    }

    @Test func decodesReviewWithOnlyAnID() throws {
        let dto = try URLSessionNetworkClient.makeDecoder().decode(ReviewDTO.self, from: Data(#"{ "id": "x" }"#.utf8))

        #expect(dto.toDomain() == Review(id: "x", author: "", content: nil, rating: nil, createdAt: nil))
    }

    @Test func prefersAuthorNameOverUsername() {
        let dto = ReviewDTO(
            id: "x", author: "handle",
            authorDetails: .init(name: "Jane Doe", username: "jdoe", rating: nil),
            content: nil, createdAt: nil
        )

        #expect(dto.toDomain().author == "Jane Doe")
    }

    @Test func parsesTimestampWithoutFractionalSeconds() throws {
        let date = try #require(ReviewDTO.parseTimestamp("2018-06-09T17:51:53Z"))

        #expect(date.timeIntervalSince1970 == 1_528_566_713)
    }

    @Test func mapsPageAndCapsTotalPages() {
        let dto = ReviewPageDTO(id: 550, page: 2, results: [], totalPages: 900, totalResults: 18_000)

        #expect(dto.toDomain() == ReviewPage(reviews: [], page: 2, totalPages: 500))
    }
}

// MARK: - Data source and repository

struct ReviewRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultMovieRepository {
        DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: client))
    }

    @Test func requestsReviewsEndpointWithPage() async throws {
        let client = StubNetworkClient(json: sampleJSON)

        _ = try await makeRepository(client).fetchMovieReviews(movieID: 550, page: 2)

        #expect(await client.requestedEndpoints == [
            Endpoint(path: "movie/550/reviews", queryItems: [URLQueryItem(name: "page", value: "2")])
        ])
    }

    @Test func returnsMappedReviewPage() async throws {
        let page = try await makeRepository(StubNetworkClient(json: sampleJSON)).fetchMovieReviews(movieID: 550, page: 1)

        #expect(page.page == 1)
        #expect(page.totalPages == 4)
        #expect(page.reviews.map(\.id) == ["5b1c13b9c3a36848f2026384", "abc"])
    }

    @Test func returnsEmptyPageForEmptyResponse() async throws {
        let json = #"{"id": 550, "page": 1, "results": [], "total_pages": 0, "total_results": 0}"#

        let page = try await makeRepository(StubNetworkClient(json: json)).fetchMovieReviews(movieID: 550, page: 1)

        #expect(page == ReviewPage(reviews: [], page: 1, totalPages: 0))
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.timeout, .timeout),
        (.notFound, .notFound),
        (.rateLimited, .rateLimited),
        (.server(statusCode: 502), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).fetchMovieReviews(movieID: 550, page: 1)
        }
    }
}

// MARK: - Use case

struct GetMovieReviewsUseCaseTests {

    @Test func returnsRequestedPage() async throws {
        let repository = StubReviewRepository([2: .success(page(2, ids: 21...40, totalPages: 3))])

        let result = try await GetMovieReviewsUseCase(repository: repository).execute(movieID: 550, page: 2)

        #expect(result == page(2, ids: 21...40, totalPages: 3))
        #expect(await repository.requestedPages == [2])
    }

    @Test func rejectsInvalidMovieIDWithoutRequest() async {
        let repository = StubReviewRepository([:])

        await #expect(throws: AppError.notFound) {
            try await GetMovieReviewsUseCase(repository: repository).execute(movieID: 0, page: 1)
        }
        #expect(await repository.requestedPages.isEmpty)
    }

    @Test func propagatesRepositoryFailure() async {
        let repository = StubReviewRepository([1: .failure(.server)])

        await #expect(throws: AppError.server) {
            try await GetMovieReviewsUseCase(repository: repository).execute(movieID: 550, page: 1)
        }
    }
}

// MARK: - ViewModel

@MainActor
struct MovieReviewsViewModelTests {

    private func makeViewModel(_ repository: any ReviewRepository) -> MovieReviewsViewModel {
        MovieReviewsViewModel(movieID: 550, getMovieReviews: GetMovieReviewsUseCase(repository: repository))
    }

    private func loadedViewModel(_ repository: ControlledReviewRepository, firstPage: ReviewPage) async -> MovieReviewsViewModel {
        let viewModel = makeViewModel(repository)
        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success(firstPage))
        await first.value
        return viewModel
    }

    // Initial load

    @Test func startsIdle() {
        #expect(makeViewModel(StubReviewRepository([:])).state == .idle)
    }

    @Test func isLoadingWhileFirstPageIsInFlight() async {
        let repository = ControlledReviewRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        #expect(viewModel.state == .loading)

        await repository.complete(with: .success(page(1, ids: 1...3, totalPages: 1)))
        await loading.value
        #expect(viewModel.state == .loaded)
    }

    @Test func showsFirstPageOnSuccess() async {
        let viewModel = makeViewModel(StubReviewRepository([1: .success(page(1, ids: 1...20, totalPages: 2))]))

        await viewModel.load()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.reviews.map(\.id) == (1...20).map { "r\($0)" })
        #expect(viewModel.hasMorePages)
    }

    @Test func showsEmptyStateForNoReviews() async {
        let viewModel = makeViewModel(StubReviewRepository([1: .success(page(1, ids: [], totalPages: 0))]))

        await viewModel.load()

        #expect(viewModel.state == .empty)
        #expect(!viewModel.hasMorePages)
    }

    @Test(arguments: [AppError.noConnection, .timeout, .notFound, .server, .invalidData])
    func showsErrorStateOnFailure(error: AppError) async {
        let viewModel = makeViewModel(StubReviewRepository([1: .failure(error)]))

        await viewModel.load()

        #expect(viewModel.state == .failed(error))
    }

    @Test func showsReviewsWithMissingInformation() async {
        let sparse = Review(id: "s", author: "", content: nil, rating: nil, createdAt: nil)
        let viewModel = makeViewModel(StubReviewRepository([
            1: .success(ReviewPage(reviews: [sparse], page: 1, totalPages: 1))
        ]))

        await viewModel.load()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.reviews == [sparse])
    }

    @Test func cancelledLoadReturnsToIdleInsteadOfError() async {
        let repository = ControlledReviewRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        loading.cancel()
        await repository.complete(with: .failure(.unknown))
        await loading.value

        #expect(viewModel.state == .idle)
    }

    // Pagination

    @Test func loadsNextPageAndAppendsReviews() async {
        let repository = StubReviewRepository([
            1: .success(page(1, ids: 1...20, totalPages: 2)),
            2: .success(page(2, ids: 21...25, totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.reviews.count == 25)
        #expect(viewModel.currentPage == 2)
        #expect(!viewModel.hasMorePages)
        #expect(await repository.requestedPages == [1, 2])
    }

    @Test func triggersPaginationNearEnd() async {
        let repository = StubReviewRepository([
            1: .success(page(1, ids: 1...20, totalPages: 2)),
            2: .success(page(2, ids: 21...40, totalPages: 2))
        ])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        // With a threshold of 3, only the last 3 of 20 reviews (18 to 20) trigger a load.
        await viewModel.loadMoreIfNeeded(currentReview: review(17))
        #expect(await repository.requestedPages == [1])

        await viewModel.loadMoreIfNeeded(currentReview: review(18))
        #expect(await repository.requestedPages == [1, 2])
    }

    @Test func preventsDuplicatePaginationRequests() async {
        let repository = ControlledReviewRepository()
        let viewModel = await loadedViewModel(repository, firstPage: page(1, ids: 1...20, totalPages: 3))

        let next = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        #expect(viewModel.paginationState == .loading)
        await viewModel.loadNextPage()
        await viewModel.loadMoreIfNeeded(currentReview: review(20))

        #expect(await repository.requestedPages == [1, 2])

        await repository.complete(with: .success(page(2, ids: 21...40, totalPages: 3)))
        await next.value
    }

    @Test func preventsDuplicateReviews() async {
        let viewModel = makeViewModel(StubReviewRepository([
            1: .success(page(1, ids: [1, 2, 3], totalPages: 2)),
            2: .success(page(2, ids: [3, 4, 1], totalPages: 2))
        ]))
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.reviews.map(\.id) == ["r1", "r2", "r3", "r4"])
    }

    @Test func stopsAtLastPage() async {
        let repository = StubReviewRepository([1: .success(page(1, ids: 1...5, totalPages: 1))])
        let viewModel = makeViewModel(repository)
        await viewModel.load()

        await viewModel.loadNextPage()
        await viewModel.loadMoreIfNeeded(currentReview: review(5))

        #expect(await repository.requestedPages == [1])
    }

    @Test func paginationFailureKeepsLoadedReviews() async {
        let viewModel = makeViewModel(StubReviewRepository([
            1: .success(page(1, ids: 1...20, totalPages: 2)),
            2: .failure(.noConnection)
        ]))
        await viewModel.load()

        await viewModel.loadNextPage()

        #expect(viewModel.state == .loaded)
        #expect(viewModel.paginationState == .failed(.noConnection))
        #expect(viewModel.reviews.count == 20)
        #expect(viewModel.currentPage == 1)
    }

    @Test func retryAfterPaginationFailureLoadsSamePage() async {
        let repository = ControlledReviewRepository()
        let viewModel = await loadedViewModel(repository, firstPage: page(1, ids: 1...20, totalPages: 2))

        let failing = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(2)
        await repository.complete(with: .failure(.timeout))
        await failing.value
        #expect(viewModel.paginationState == .failed(.timeout))

        let retry = Task { await viewModel.loadNextPage() }
        await repository.waitForCalls(3)
        await repository.complete(with: .success(page(2, ids: 21...30, totalPages: 2)))
        await retry.value

        #expect(await repository.requestedPages == [1, 2, 2])
        #expect(viewModel.paginationState == .idle)
        #expect(viewModel.reviews.count == 30)
    }
}

// MARK: - Navigation from movie details

@MainActor
struct MovieDetailsReviewsNavigationTests {

    private struct DetailsRepository: MovieRepository {
        func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
            throw .unknown
        }

        func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
            MovieDetails(id: movieID, title: "Fight Club", overview: nil, posterURL: nil, backdropURL: nil,
                         releaseDate: nil, rating: nil, genres: [], runtime: nil, status: nil)
        }
    }

    @Test func showReviewsPushesReviewsRouteAfterDetailsLoad() async {
        let router = AppRouter()
        let viewModel = MovieDetailsViewModel(
            movieID: 550,
            getMovieDetails: GetMovieDetailsUseCase(repository: DetailsRepository()),
            onShowReviews: { router.push(.movieReviews(movieID: $0.id, movieTitle: $0.title)) }
        )

        viewModel.showReviews()
        #expect(router.path.isEmpty)

        await viewModel.load()
        viewModel.showReviews()
        #expect(router.path == [.movieReviews(movieID: 550, movieTitle: "Fight Club")])
    }
}
