//
//  GenreTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

private struct StubGenreRepository: GenreRepository {
    let result: Result<[Genre], AppError>

    func fetchMovieGenres() async throws(AppError) -> [Genre] {
        try result.get()
    }
}

/// Holds each fetch until the test releases it, so in-flight state can be observed.
private actor ControlledGenreRepository: GenreRepository {

    private var pending: [CheckedContinuation<Result<[Genre], AppError>, Never>] = []
    private(set) var callCount = 0

    func fetchMovieGenres() async throws(AppError) -> [Genre] {
        callCount += 1
        let result = await withCheckedContinuation { pending.append($0) }
        return try result.get()
    }

    func complete(with result: Result<[Genre], AppError>) {
        guard !pending.isEmpty else { return }
        pending.removeFirst().resume(returning: result)
    }

    func waitForCalls(_ count: Int) async {
        while callCount < count || pending.isEmpty {
            await Task.yield()
        }
    }
}

private let sampleJSON = #"""
{
  "genres": [
    { "id": 28, "name": "Action" },
    { "id": 12, "name": "Adventure" },
    { "id": 16, "name": "Animation" }
  ]
}
"""#

private let action = Genre(id: 28, name: "Action")
private let comedy = Genre(id: 35, name: "Comedy")
private let drama = Genre(id: 18, name: "Drama")

// MARK: - DTO mapping

struct GenreDTOTests {

    @Test func mapsDTOToDomainEntity() {
        let dto = GenreDTO(id: 28, name: "Action")

        #expect(dto.toDomain() == Genre(id: 28, name: "Action"))
    }

    @Test func decodesTMDBGenreListResponse() throws {
        let response = try URLSessionNetworkClient.makeDecoder()
            .decode(GenreListResponseDTO.self, from: Data(sampleJSON.utf8))

        #expect(response.genres == [
            GenreDTO(id: 28, name: "Action"),
            GenreDTO(id: 12, name: "Adventure"),
            GenreDTO(id: 16, name: "Animation")
        ])
    }
}

// MARK: - Data source and repository

struct GenreRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultGenreRepository {
        DefaultGenreRepository(remoteDataSource: GenreRemoteDataSource(client: client))
    }

    @Test func requestsGenreListEndpoint() async throws {
        let client = StubNetworkClient(json: sampleJSON)

        _ = try await makeRepository(client).fetchMovieGenres()

        let endpoints = await client.requestedEndpoints
        #expect(endpoints == [Endpoint(path: "genre/movie/list")])
    }

    @Test func returnsMappedGenres() async throws {
        let genres = try await makeRepository(StubNetworkClient(json: sampleJSON)).fetchMovieGenres()

        #expect(genres == [
            Genre(id: 28, name: "Action"),
            Genre(id: 12, name: "Adventure"),
            Genre(id: 16, name: "Animation")
        ])
    }

    @Test func returnsEmptyListForEmptyResponse() async throws {
        let genres = try await makeRepository(StubNetworkClient(json: #"{"genres": []}"#)).fetchMovieGenres()

        #expect(genres.isEmpty)
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.unauthorized, .unauthorized),
        (.server(statusCode: 500), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).fetchMovieGenres()
        }
    }

    @Test func mapsMalformedResponseToInvalidData() async {
        await #expect(throws: AppError.invalidData) {
            try await makeRepository(StubNetworkClient(json: #"{"results": []}"#)).fetchMovieGenres()
        }
    }
}

// MARK: - Use case

struct GetMovieGenresUseCaseTests {

    @Test func returnsGenresSortedByName() async throws {
        let useCase = GetMovieGenresUseCase(repository: StubGenreRepository(result: .success([drama, action, comedy])))

        #expect(try await useCase.execute() == [action, comedy, drama])
    }

    @Test func returnsEmptyList() async throws {
        let useCase = GetMovieGenresUseCase(repository: StubGenreRepository(result: .success([])))

        #expect(try await useCase.execute().isEmpty)
    }

    @Test func propagatesRepositoryFailure() async {
        let useCase = GetMovieGenresUseCase(repository: StubGenreRepository(result: .failure(.server)))

        await #expect(throws: AppError.server) {
            try await useCase.execute()
        }
    }
}

// MARK: - ViewModel

@MainActor
struct GenreViewModelTests {

    private func makeViewModel(
        _ repository: any GenreRepository,
        onGenreSelected: @escaping (Genre) -> Void = { _ in }
    ) -> GenreViewModel {
        GenreViewModel(
            getMovieGenres: GetMovieGenresUseCase(repository: repository),
            onGenreSelected: onGenreSelected
        )
    }

    @Test func startsIdle() {
        #expect(makeViewModel(StubGenreRepository(result: .success([]))).state == .idle)
    }

    @Test func isLoadingWhileRequestIsInFlight() async {
        let repository = ControlledGenreRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)

        #expect(viewModel.state == .loading)

        await repository.complete(with: .success([action]))
        await loading.value
        #expect(viewModel.state == .loaded([action]))
    }

    @Test func showsGenresOnSuccess() async {
        let viewModel = makeViewModel(StubGenreRepository(result: .success([drama, action])))

        await viewModel.load()

        #expect(viewModel.state == .loaded([action, drama]))
    }

    @Test func showsEmptyStateForNoGenres() async {
        let viewModel = makeViewModel(StubGenreRepository(result: .success([])))

        await viewModel.load()

        #expect(viewModel.state == .empty)
    }

    @Test(arguments: [AppError.noConnection, .unauthorized, .server, .invalidData])
    func showsErrorStateOnFailure(error: AppError) async {
        let viewModel = makeViewModel(StubGenreRepository(result: .failure(error)))

        await viewModel.load()

        #expect(viewModel.state == .failed(error))
    }

    @Test func retryAfterFailureLoadsGenres() async {
        let repository = ControlledGenreRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await repository.complete(with: .failure(.noConnection))
        await first.value
        #expect(viewModel.state == .failed(.noConnection))

        let retry = Task { await viewModel.load() }
        await repository.waitForCalls(2)
        await repository.complete(with: .success([action]))
        await retry.value
        #expect(viewModel.state == .loaded([action]))
    }

    @Test func ignoresLoadWhileAlreadyLoading() async {
        let repository = ControlledGenreRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        await viewModel.load()

        #expect(await repository.callCount == 1)

        await repository.complete(with: .success([action]))
        await first.value
    }

    @Test func loadIfNeededDoesNotReloadLoadedGenres() async {
        let repository = ControlledGenreRepository()
        let viewModel = makeViewModel(repository)

        let first = Task { await viewModel.loadIfNeeded() }
        await repository.waitForCalls(1)
        await repository.complete(with: .success([action]))
        await first.value

        await viewModel.loadIfNeeded()

        #expect(await repository.callCount == 1)
        #expect(viewModel.state == .loaded([action]))
    }

    @Test func cancelledLoadReturnsToIdleInsteadOfError() async {
        let repository = ControlledGenreRepository()
        let viewModel = makeViewModel(repository)

        let loading = Task { await viewModel.load() }
        await repository.waitForCalls(1)
        loading.cancel()
        await repository.complete(with: .failure(.unknown))
        await loading.value

        #expect(viewModel.state == .idle)
    }

    @Test func selectingGenreNotifiesSelectionHandler() {
        var selected: [Genre] = []
        let viewModel = makeViewModel(StubGenreRepository(result: .success([action]))) { selected.append($0) }

        viewModel.select(action)

        #expect(selected == [action])
    }

    @Test func selectingGenreInAppPushesMovieDiscoveryRoute() {
        let router = AppRouter()
        let viewModel = makeViewModel(StubGenreRepository(result: .success([action]))) { genre in
            router.push(.movies(genreID: genre.id, genreName: genre.name))
        }

        viewModel.select(action)

        #expect(router.path == [.movies(genreID: 28, genreName: "Action")])
    }
}
