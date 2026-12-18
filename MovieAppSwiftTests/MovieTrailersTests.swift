//
//  MovieTrailersTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

private actor StubVideoRepository: VideoRepository {

    private let result: Result<[MovieVideo], AppError>
    private(set) var requestedMovieIDs: [Int] = []

    init(_ result: Result<[MovieVideo], AppError>) {
        self.result = result
    }

    func fetchMovieVideos(movieID: Int) async throws(AppError) -> [MovieVideo] {
        requestedMovieIDs.append(movieID)
        return try result.get()
    }
}

/// Records every URL it is asked to open and answers with a fixed result.
@MainActor
private final class URLOpenerSpy {
    private(set) var openedURLs: [URL] = []
    var accepts = true

    func open(_ url: URL) async -> Bool {
        openedURLs.append(url)
        return accepts
    }
}

private func video(
    _ id: String,
    key: String = "BdJKm16Co6M",
    site: String = "YouTube",
    type: String = "Trailer",
    official: Bool = true,
    published: TimeInterval? = nil
) -> MovieVideo {
    MovieVideo(
        id: id, name: "Video \(id)", key: key, site: site, type: type,
        isOfficial: official, publishedAt: published.map(Date.init(timeIntervalSince1970:))
    )
}

private let sampleJSON = #"""
{
  "id": 550,
  "results": [
    {
      "iso_639_1": "en",
      "iso_3166_1": "US",
      "name": "Fight Club - Theatrical Trailer",
      "key": "BdJKm16Co6M",
      "site": "YouTube",
      "size": 1080,
      "type": "Trailer",
      "official": true,
      "published_at": "2014-10-02T19:20:22.000Z",
      "id": "5c9294240e0a267cd516835f"
    },
    {
      "name": "Behind the scenes",
      "key": "123456789",
      "site": "Vimeo",
      "type": "Behind the Scenes",
      "official": false,
      "published_at": "2015-01-01T00:00:00Z",
      "id": "vimeo-1"
    },
    { "id": "bare" }
  ]
}
"""#

// MARK: - DTO mapping

struct MovieVideoDTOTests {

    @Test func decodesTMDBVideosResponse() throws {
        let response = try URLSessionNetworkClient.makeDecoder()
            .decode(MovieVideoListDTO.self, from: Data(sampleJSON.utf8))

        #expect(response.results.count == 3)
        #expect(response.results.first?.key == "BdJKm16Co6M")
        #expect(response.results.first?.official == true)
    }

    @Test func mapsDTOToDomainEntity() throws {
        let dto = MovieVideoDTO(
            id: "5c9294240e0a267cd516835f", name: "Fight Club - Theatrical Trailer",
            key: "BdJKm16Co6M", site: "YouTube", type: "Trailer",
            official: true, publishedAt: "2014-10-02T19:20:22.000Z"
        )

        let video = dto.toDomain()

        #expect(video.id == "5c9294240e0a267cd516835f")
        #expect(video.name == "Fight Club - Theatrical Trailer")
        #expect(video.key == "BdJKm16Co6M")
        #expect(video.site == "YouTube")
        #expect(video.type == "Trailer")
        #expect(video.isOfficial)
        #expect(video.publishedAt == Date(timeIntervalSince1970: 1_412_277_622))
    }

    @Test func mapsMissingFieldsToEmptyValues() {
        let dto = MovieVideoDTO(id: "bare", name: nil, key: nil, site: nil, type: nil, official: nil, publishedAt: nil)

        #expect(dto.toDomain() == MovieVideo(
            id: "bare", name: "", key: "", site: "", type: "", isOfficial: false, publishedAt: nil
        ))
    }
}

// MARK: - YouTube identification and URLs

struct YouTubeTests {

    @Test func identifiesYouTubeVideosRegardlessOfCase() {
        #expect(video("a", site: "YouTube").isYouTube)
        #expect(video("b", site: "youtube").isYouTube)
        #expect(!video("c", site: "Vimeo").isYouTube)
        #expect(!video("d", site: "").isYouTube)
    }

    @Test(arguments: [
        ("BdJKm16Co6M", "BdJKm16Co6M"),
        ("  a_b-C1d2E3f  ", "a_b-C1d2E3f"),
        ("https://www.youtube.com/watch?v=BdJKm16Co6M", "BdJKm16Co6M"),
        ("https://m.youtube.com/watch?feature=share&v=BdJKm16Co6M", "BdJKm16Co6M"),
        ("https://youtu.be/BdJKm16Co6M", "BdJKm16Co6M"),
        ("https://www.youtube.com/embed/BdJKm16Co6M", "BdJKm16Co6M"),
        ("https://youtube.com/shorts/BdJKm16Co6M", "BdJKm16Co6M")
    ])
    func extractsVideoID(key: String, expected: String) {
        #expect(YouTube.videoID(from: key) == expected)
    }

    @Test(arguments: [
        "",
        "short",
        "BdJKm16Co6M1",
        "BdJKm16Co6!",
        "https://vimeo.com/BdJKm16Co6M",
        "https://www.youtube.com/watch?v=bad",
        "https://www.youtube.com/channel/UCabcdefghij",
        "https://evil-youtube.com/watch?v=BdJKm16Co6M"
    ])
    func rejectsInvalidVideoInformation(key: String) {
        #expect(YouTube.videoID(from: key) == nil)
    }

    @Test func generatesWatchURL() {
        #expect(video("a").youTubeURL == URL(string: "https://www.youtube.com/watch?v=BdJKm16Co6M"))
    }

    @Test func generatesThumbnailURL() {
        #expect(video("a").youTubeThumbnailURL == URL(string: "https://img.youtube.com/vi/BdJKm16Co6M/hqdefault.jpg"))
    }

    @Test func hasNoURLForVideoOnAnotherSite() {
        let vimeo = video("a", key: "BdJKm16Co6M", site: "Vimeo")

        #expect(vimeo.youTubeID == nil)
        #expect(vimeo.youTubeURL == nil)
    }

    @Test func hasNoURLForInvalidKey() {
        let broken = video("a", key: "not a key")

        #expect(broken.youTubeID == nil)
        #expect(broken.youTubeURL == nil)
        #expect(YouTube.watchURL(videoID: "bad") == nil)
    }
}

// MARK: - Data source and repository

struct VideoRepositoryTests {

    private func makeRepository(_ client: StubNetworkClient) -> DefaultMovieRepository {
        DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: client))
    }

    @Test func requestsVideosEndpoint() async throws {
        let client = StubNetworkClient(json: sampleJSON)

        _ = try await makeRepository(client).fetchMovieVideos(movieID: 550)

        #expect(await client.requestedEndpoints == [Endpoint(path: "movie/550/videos")])
    }

    @Test func returnsEveryVideoMapped() async throws {
        let videos = try await makeRepository(StubNetworkClient(json: sampleJSON)).fetchMovieVideos(movieID: 550)

        #expect(videos.map(\.id) == ["5c9294240e0a267cd516835f", "vimeo-1", "bare"])
    }

    @Test func returnsEmptyListForEmptyResponse() async throws {
        let videos = try await makeRepository(StubNetworkClient(json: #"{"id": 550, "results": []}"#))
            .fetchMovieVideos(movieID: 550)

        #expect(videos.isEmpty)
    }

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.notFound, .notFound),
        (.server(statusCode: 500), .server),
        (.decodingFailed, .invalidData)
    ])
    func mapsNetworkFailureToAppError(networkError: NetworkError, expected: AppError) async {
        await #expect(throws: expected) {
            try await makeRepository(StubNetworkClient(error: networkError)).fetchMovieVideos(movieID: 550)
        }
    }
}

// MARK: - Use case

struct GetMovieVideosUseCaseTests {

    @Test func returnsYouTubeVideos() async throws {
        let repository = StubVideoRepository(.success([video("a")]))

        let videos = try await GetMovieVideosUseCase(repository: repository).execute(movieID: 550)

        #expect(videos == [video("a")])
        #expect(await repository.requestedMovieIDs == [550])
    }

    @Test func returnsEmptyListWhenMovieHasNoVideos() async throws {
        let videos = try await GetMovieVideosUseCase(repository: StubVideoRepository(.success([]))).execute(movieID: 550)

        #expect(videos.isEmpty)
    }

    @Test func leavesOutOtherSitesAndInvalidKeys() async throws {
        let repository = StubVideoRepository(.success([
            video("vimeo", site: "Vimeo"),
            video("broken", key: "???"),
            video("empty", key: ""),
            video("good")
        ]))

        let videos = try await GetMovieVideosUseCase(repository: repository).execute(movieID: 550)

        #expect(videos.map(\.id) == ["good"])
    }

    @Test func prioritizesOfficialTrailers() async throws {
        let repository = StubVideoRepository(.success([
            video("clip", type: "Clip", official: true, published: 400),
            video("teaser", type: "Teaser", official: true, published: 300),
            video("fan trailer", type: "Trailer", official: false, published: 500),
            video("old official", type: "Trailer", official: true, published: 100),
            video("new official", type: "Trailer", official: true, published: 200)
        ]))

        let videos = try await GetMovieVideosUseCase(repository: repository).execute(movieID: 550)

        #expect(videos.map(\.id) == ["new official", "old official", "fan trailer", "teaser", "clip"])
    }

    @Test func keepsTMDBOrderForEqualVideos() {
        let videos = [video("first"), video("second"), video("third")]

        #expect(GetMovieVideosUseCase.prioritized(videos).map(\.id) == ["first", "second", "third"])
    }

    @Test func rejectsInvalidMovieIDWithoutRequest() async {
        let repository = StubVideoRepository(.success([video("a")]))

        await #expect(throws: AppError.notFound) {
            try await GetMovieVideosUseCase(repository: repository).execute(movieID: -5)
        }
        #expect(await repository.requestedMovieIDs.isEmpty)
    }

    @Test func propagatesRepositoryFailure() async {
        await #expect(throws: AppError.timeout) {
            try await GetMovieVideosUseCase(repository: StubVideoRepository(.failure(.timeout))).execute(movieID: 550)
        }
    }
}

// MARK: - ViewModel

@MainActor
struct MovieTrailersViewModelTests {

    private func makeViewModel(
        _ result: Result<[MovieVideo], AppError>,
        opener: URLOpenerSpy = URLOpenerSpy()
    ) -> MovieTrailersViewModel {
        MovieTrailersViewModel(
            movieID: 550,
            getMovieVideos: GetMovieVideosUseCase(repository: StubVideoRepository(result)),
            openURL: opener.open
        )
    }

    @Test func startsIdle() {
        #expect(makeViewModel(.success([])).state == .idle)
    }

    @Test func showsPrioritizedTrailers() async {
        let teaser = video("teaser", type: "Teaser")
        let trailer = video("trailer")
        let viewModel = makeViewModel(.success([teaser, trailer]))

        await viewModel.load()

        #expect(viewModel.state == .loaded([trailer, teaser]))
    }

    @Test func showsEmptyStateWhenNoTrailersAreAvailable() async {
        let viewModel = makeViewModel(.success([]))

        await viewModel.load()

        #expect(viewModel.state == .empty)
    }

    @Test func showsEmptyStateWhenNoVideoIsOnYouTube() async {
        let viewModel = makeViewModel(.success([video("v", site: "Vimeo"), video("b", key: "bad")]))

        await viewModel.load()

        #expect(viewModel.state == .empty)
    }

    @Test(arguments: [AppError.noConnection, .notFound, .server])
    func showsErrorStateOnFailure(error: AppError) async {
        let viewModel = makeViewModel(.failure(error))

        await viewModel.load()

        #expect(viewModel.state == .failed(error))
    }

    @Test func selectingTrailerOpensYouTubeURL() async {
        let opener = URLOpenerSpy()
        let viewModel = makeViewModel(.success([video("a")]), opener: opener)

        await viewModel.select(video("a"))

        #expect(opener.openedURLs == [URL(string: "https://www.youtube.com/watch?v=BdJKm16Co6M")!])
        #expect(viewModel.unavailableVideo == nil)
    }

    @Test func flagsVideoThatCannotBeOpened() async {
        let opener = URLOpenerSpy()
        opener.accepts = false
        let viewModel = makeViewModel(.success([video("a")]), opener: opener)

        await viewModel.select(video("a"))

        #expect(viewModel.unavailableVideo == video("a"))
    }

    @Test func flagsInvalidVideoWithoutOpeningAnything() async {
        let opener = URLOpenerSpy()
        let viewModel = makeViewModel(.success([]), opener: opener)
        let broken = video("broken", key: "bad")

        await viewModel.select(broken)

        #expect(opener.openedURLs.isEmpty)
        #expect(viewModel.unavailableVideo == broken)
    }
}

// MARK: - Navigation from movie details

@MainActor
struct MovieDetailsTrailersNavigationTests {

    private struct DetailsRepository: MovieRepository {
        func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
            throw .unknown
        }

        func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
            MovieDetails(id: movieID, title: "Fight Club", overview: nil, posterURL: nil, backdropURL: nil,
                         releaseDate: nil, rating: nil, genres: [], runtime: nil, status: nil)
        }
    }

    @Test func showTrailersPushesTrailersRouteAfterDetailsLoad() async {
        let router = AppRouter()
        let viewModel = MovieDetailsViewModel(
            movieID: 550,
            getMovieDetails: GetMovieDetailsUseCase(repository: DetailsRepository()),
            onShowTrailers: { router.push(.movieTrailers(movieID: $0.id, movieTitle: $0.title)) }
        )

        viewModel.showTrailers()
        #expect(router.path.isEmpty)

        await viewModel.load()
        viewModel.showTrailers()
        #expect(router.path == [.movieTrailers(movieID: 550, movieTitle: "Fight Club")])
    }
}
