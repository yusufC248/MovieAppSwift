//
//  MovieDetailsTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

private actor StubMovieDetailsRepository: MovieRepository {

    private let result: Result<MovieDetails, AppError>
    private(set) var requestedMovieIDs: [Int] = []

    init(_ result: Result<MovieDetails, AppError>) {
        self.result = result
    }

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        throw .unknown
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        requestedMovieIDs.append(movieID)
        return try result.get()
    }
}

/// Holds each fetch until the test releases it, so in-flight state can be observed.
private actor ControlledMovieDetailsRepository: MovieRepository {

    private var pending: [CheckedContinuation<Result<MovieDetails, AppError>, Never>] = []
    private(set) var callCount = 0

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        throw .unknown
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        callCount += 1
        let result = await withCheckedContinuation { pending.append($0) }
        return try result.get()
    }

    func complete(with result: Result<MovieDetails, AppError>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().resume(returning: result)
    }

    func waitForCalls(_ count: Int) async {
        while callCount < count || pending.isEmpty {
            await Task.yield()
        }
    }
}

private let fightClub = MovieDetails(
    id: 550, title: "Fight Club", overview: "An insomniac office worker forms an underground club.",
    posterURL: URL(string: "https://image.tmdb.org/t/p/w342/poster.jpg"),
    backdropURL: URL(string: "https://image.tmdb.org/t/p/w780/backdrop.jpg"),
    releaseDate: nil, rating: 8.4,
    genres: [Genre(id: 18, name: "Drama")], runtime: 139, status: "Released"
)

private let completeJSON = #"""
{
  "id": 550,
  "title": "Fight Club",
  "original_title": "Fight Club",
  "overview": "An insomniac office worker forms an underground club.",
  "poster_path": "/poster.jpg",
  "backdrop_path": "/backdrop.jpg",
  "release_date": "1999-10-15",
  "vote_average": 8.4,
  "vote_count": 30000,
  "genres": [{ "id": 18, "name": "Drama" }, { "id": 53, "name": "Thriller" }],
  "runtime": 139,
  "status": "Released",
  "tagline": "Mischief. Mayhem. Soap.",
  "budget": 63000000
}
"""#

/// Only the ID: every other field is absent.
private let minimalJSON = #"{ "id": 7 }"#

/// Fields present but empty, as TMDB sends for little-known movies.
private let blankJSON = #"""
{
  "id": 8,
  "title": "Untitled Project",
  "overview": "",
  "poster_path": null,
  "backdrop_path": null,
  "release_date": "",
  "vote_average": 0.0,
  "vote_count": 0,
  "genres": [],
  "runtime": 0,
  "status": ""
}
"""#

private func decode(_ json: String) throws -> MovieDetailsDTO {
    try URLSessionNetworkClient.makeDecoder().decode(MovieDetailsDTO.self, from: Data(json.utf8))
}

// MARK: - DTO mapping

struct MovieDetailsDTOTests {

    @Test func mapsCompleteResponseToDomainEntity() throws {
        let details = try decode(completeJSON).toDomain()

        #expect(details.id == 550)
        #expect(details.title == "Fight Club")
        #expect(details.overview == "An insomniac office worker forms an underground club.")
        #expect(details.posterURL == URL(string: "https://image.tmdb.org/t/p/w342/poster.jpg"))
        #expect(details.backdropURL == URL(string: "https://image.tmdb.org/t/p/w780/backdrop.jpg"))
        #expect(details.rating == 8.4)
        #expect(details.genres == [Genre(id: 18, name: "Drama"), Genre(id: 53, name: "Thriller")])
        #expect(details.runtime == 139)
        #expect(details.status == "Released")
        let date = try #require(details.releaseDate)
        #expect(Calendar.current.dateComponents([.year, .month, .day], from: date)
            == DateComponents(year: 1999, month: 10, day: 15))
    }

    @Test func decodesResponseWithOnlyAnID() throws {
        let details = try decode(minimalJSON).toDomain()

        #expect(details == MovieDetails(
            id: 7, title: "", overview: nil, posterURL: nil, backdropURL: nil,
            releaseDate: nil, rating: nil, genres: [], runtime: nil, status: nil
        ))
    }

    @Test func treatsBlankAndZeroValuesAsMissing() throws {
        let details = try decode(blankJSON).toDomain()

        #expect(details.title == "Untitled Project")
        #expect(details.overview == nil)
        #expect(details.posterURL == nil)
        #expect(details.backdropURL == nil)
        #expect(details.releaseDate == nil)
        #expect(details.rating == nil)
        #expect(details.genres.isEmpty)
        #expect(details.runtime == nil)
        #expect(details.status == nil)
    }

    @Test func fallsBackToOriginalTitle() throws {
        let details = try decode(#"{ "id": 9, "title": "", "original_title": "Amélie" }"#).toDomain()

        #expect(details.title == "Amélie")
    }
}

// MARK: - Data source and repository

struct MovieDetailsRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultMovieRepository {
        DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: client))
    }

    @Test func requestsMovieDetailsEndpoint() async throws {
        let client = StubNetworkClient(json: completeJSON)

        _ = try await makeRepository(client).fetchMovieDetails(movieID: 550)

        #expect(await client.requestedEndpoints == [Endpoint(path: "movie/550")])
    }

    @Test func returnsMappedDetails() async throws {
        let details = try await makeRepository(StubNetworkClient(json: completeJSON)).fetchMovieDetails(movieID: 550)

        #expect(details.id == 550)
        #expect(details.title == "Fight Club")
    }

    @Test func mapsUnknownMovieToNotFound() async {
        await #expect(throws: AppError.notFound) {
            try await makeRepository(StubNetworkClient(error: .notFound)).fetchMovieDetails(movieID: 999_999_999)
        }
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.timeout, .timeout),
        (.unauthorized, .unauthorized),
        (.server(statusCode: 500), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).fetchMovieDetails(movieID: 550)
        }
    }

    @Test func mapsMalformedResponseToInvalidData() async {
        await #expect(throws: AppError.invalidData) {
            try await makeRepository(StubNetworkClient(json: #"{ "title": "No ID" }"#)).fetchMovieDetails(movieID: 550)
        }
    }
}

// MARK: - Use case

struct GetMovieDetailsUseCaseTests {

    @Test func returnsDetailsForMovie() async throws {
        let repository = StubMovieDetailsRepository(.success(fightClub))

        let details = try await GetMovieDetailsUseCase(repository: repository).execute(movieID: 550)

        #expect(details == fightClub)
        #expect(await repository.requestedMovieIDs == [550])
    }

    @Test(arguments: [0, -1])
    func rejectsInvalidMovieIDWithoutRequest(movieID: Int) async {
        let repository = StubMovieDetailsRepository(.success(fightClub))

        await #expect(throws: AppError.notFound) {
            try await GetMovieDetailsUseCase(repository: repository).execute(movieID: movieID)
        }
        #expect(await repository.requestedMovieIDs.isEmpty)
    }

    @Test func propagatesRepositoryFailure() async {
        let repository = StubMovieDetailsRepository(.failure(.server))

        await #expect(throws: AppError.server) {
            try await GetMovieDetailsUseCase(repository: repository).execute(movieID: 550)
        }
    }
}

// MARK: - ViewModel

@MainActor
struct MovieDetailsViewModelTests {

    private func makeViewModel(_ repository: any MovieRepository, movieID: Int = 550) -> MovieDetailsViewModel {
        MovieDetailsViewModel(movieID: movieID, getMovieDetails: GetMovieDetailsUseCase(repository: repository))
    }

    @Test func startsIdle() {
        #expect(makeViewModel(StubMovieDetailsRepository(.success(fightClub))).state == .idle)
    }

    @Test func goesFromLoadingToLoaded() async {
        let repository = ControlledMovieDetailsRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        #expect(viewModel.state == .loading)

        await repository.complete(with: .success(fightClub))
        await loading.value
        #expect(viewModel.state == .loaded(fightClub))
    }

    @Test func showsIncompleteDetails() async {
        let incomplete = MovieDetails(
            id: 7, title: "", overview: nil, posterURL: nil, backdropURL: nil,
            releaseDate: nil, rating: nil, genres: [], runtime: nil, status: nil
        )
        let viewModel = makeViewModel(StubMovieDetailsRepository(.success(incomplete)), movieID: 7)

        await viewModel.load()

        #expect(viewModel.state == .loaded(incomplete))
    }

    @Test(arguments: [AppError.noConnection, .timeout, .notFound, .server, .invalidData])
    func goesFromLoadingToFailed(error: AppError) async {
        let viewModel = makeViewModel(StubMovieDetailsRepository(.failure(error)))

        await viewModel.load()

        #expect(viewModel.state == .failed(error))
    }

    @Test func invalidMovieIDFailsAsNotFound() async {
        let viewModel = makeViewModel(StubMovieDetailsRepository(.success(fightClub)), movieID: 0)

        await viewModel.load()

        #expect(viewModel.state == .failed(.notFound))
    }

    @Test func retryAfterFailureLoadsDetails() async {
        let repository = ControlledMovieDetailsRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .failure(.noConnection))
        await first.value
        #expect(viewModel.state == .failed(.noConnection))

        let retry = Task { await viewModel.load() }
        await repository.waitForCalls(2)
        #expect(viewModel.state == .loading)
        await repository.complete(with: .success(fightClub))
        await retry.value
        #expect(viewModel.state == .loaded(fightClub))
    }

    @Test func ignoresLoadWhileAlreadyLoading() async {
        let repository = ControlledMovieDetailsRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await viewModel.load()

        #expect(await repository.callCount == 1)

        await repository.complete(with: .success(fightClub))
        await first.value
    }

    @Test func loadIfNeededDoesNotReloadLoadedDetails() async {
        let repository = StubMovieDetailsRepository(.success(fightClub))
        let viewModel = makeViewModel(repository)

        await viewModel.loadIfNeeded()
        await viewModel.loadIfNeeded()

        #expect(await repository.requestedMovieIDs == [550])
    }

    @Test func cancelledLoadReturnsToIdleInsteadOfError() async {
        let repository = ControlledMovieDetailsRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        loading.cancel()
        await repository.complete(with: .failure(.unknown))
        await loading.value

        #expect(viewModel.state == .idle)
    }
}
