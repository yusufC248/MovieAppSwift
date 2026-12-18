//
//  IntegrationTests.swift
//  MovieAppSwiftTests
//
//  Runs whole user flows through the app's real wiring: `CompositionRoot`, the real
//  repositories, data sources, DTO mapping and use cases, with only the network stubbed.
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Fixtures

private enum Fixture {

    static let genres = #"""
    { "genres": [ { "id": 35, "name": "Comedy" }, { "id": 28, "name": "Action" } ] }
    """#

    /// A discover page of movies with IDs `ids`.
    static func movies(page: Int, ids: ClosedRange<Int>, totalPages: Int) -> String {
        let results = ids.map { id in
            #"{ "id": \#(id), "title": "Movie \#(id)", "poster_path": "/p\#(id).jpg", "release_date": "2020-01-01", "vote_average": 7.0, "vote_count": 10 }"#
        }
        return #"{ "page": \#(page), "results": [\#(results.joined(separator: ","))], "total_pages": \#(totalPages), "total_results": 999 }"#
    }

    static func details(id: Int, title: String) -> String {
        #"""
        { "id": \#(id), "title": "\#(title)", "overview": "Overview", "runtime": 120, "status": "Released",
          "genres": [ { "id": 28, "name": "Action" } ], "vote_average": 8.0, "vote_count": 100 }
        """#
    }

    static func reviews(page: Int, ids: ClosedRange<Int>, totalPages: Int) -> String {
        let results = ids.map { id in
            #"{ "id": "review-\#(id)", "author": "Author \#(id)", "content": "Review \#(id)", "created_at": "2020-01-01T00:00:00.000Z" }"#
        }
        return #"{ "id": 1, "page": \#(page), "results": [\#(results.joined(separator: ","))], "total_pages": \#(totalPages), "total_results": 999 }"#
    }

    static let videos = #"""
    { "id": 1, "results": [
      { "id": "teaser", "name": "Teaser", "key": "SUXWAEX2jlg", "site": "YouTube", "type": "Teaser", "official": true },
      { "id": "vimeo", "name": "Clip", "key": "12345", "site": "Vimeo", "type": "Clip", "official": true },
      { "id": "trailer", "name": "Official Trailer", "key": "BdJKm16Co6M", "site": "YouTube", "type": "Trailer", "official": true }
    ] }
    """#
}

/// Records links the app asks the system to open.
@MainActor
private final class OpenedLinks {
    private(set) var urls: [URL] = []

    func open(_ url: URL) async -> Bool {
        urls.append(url)
        return true
    }
}

@MainActor
private struct App {
    let client = RoutingStubNetworkClient()
    let links = OpenedLinks()
    let root: CompositionRoot

    init() {
        root = CompositionRoot(networkClient: client, openURL: links.open)
    }

    var router: AppRouter { root.router }

    /// Simulates the back button or swipe.
    func goBack() {
        router.path = Array(router.path.dropLast())
    }
}

// MARK: - Flows

@MainActor
struct IntegrationTests {

    @Test func completeGenreDiscoveryFlow() async throws {
        let app = App()
        await app.client.respond(to: .init("genre/movie/list"), json: Fixture.genres)
        await app.client.respond(to: .init("discover/movie", page: 1), json: Fixture.movies(page: 1, ids: 1...20, totalPages: 2))

        let genres = try #require(app.root.makeGenreViewModel())
        await genres.loadIfNeeded()
        let action = Genre(id: 28, name: "Action")
        #expect(genres.state == .loaded([action, Genre(id: 35, name: "Comedy")]))

        genres.select(action)
        #expect(app.router.path == [.movies(genreID: 28, genreName: "Action")])

        let movies = try #require(app.root.makeMovieListViewModel(genreID: 28))
        await movies.loadIfNeeded()
        #expect(movies.state == .loaded)
        #expect(movies.movies.count == 20)

        let discover = try #require(await app.client.requestedEndpoints.last)
        #expect(discover.path == "discover/movie")
        #expect(discover.queryItems.contains(URLQueryItem(name: "with_genres", value: "28")))
    }

    @Test func movieSelectionFlow() async throws {
        let app = App()
        await app.client.respond(to: .init("discover/movie", page: 1), json: Fixture.movies(page: 1, ids: 1...5, totalPages: 1))
        app.router.path = [.movies(genreID: 28, genreName: "Action")]

        let movies = try #require(app.root.makeMovieListViewModel(genreID: 28))
        await movies.load()
        movies.select(movies.movies[2])
        movies.select(movies.movies[2])

        #expect(app.router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 3)])
    }

    @Test func movieDetailsLoading() async throws {
        let app = App()
        await app.client.respond(to: .init("movie/550"), json: Fixture.details(id: 550, title: "Fight Club"))
        await app.client.respond(to: .init("movie/550/videos"), json: Fixture.videos)
        await app.client.respond(to: .init("movie/550/reviews", page: 1), json: Fixture.reviews(page: 1, ids: 1...3, totalPages: 1))

        let details = try #require(app.root.makeMovieDetailsViewModel(movieID: 550))
        let trailers = try #require(app.root.makeTrailersViewModel(movieID: 550))
        let reviews = try #require(app.root.makeReviewsViewModel(movieID: 550))
        await details.loadIfNeeded()
        await trailers.loadIfNeeded()
        await reviews.loadIfNeeded()

        guard case .loaded(let movie) = details.state else {
            Issue.record("Expected loaded details, got \(details.state)")
            return
        }
        #expect(movie.title == "Fight Club")
        #expect(movie.runtime == 120)
        #expect(movie.genres == [Genre(id: 28, name: "Action")])
        #expect(trailers.hasVideos)
        #expect(reviews.reviews.count == 3)
    }

    @Test func movieReviewsLoading() async throws {
        let app = App()
        await app.client.respond(to: .init("movie/550"), json: Fixture.details(id: 550, title: "Fight Club"))
        await app.client.respond(to: .init("movie/550/reviews", page: 1), json: Fixture.reviews(page: 1, ids: 1...20, totalPages: 2))
        await app.client.respond(to: .init("movie/550/reviews", page: 2), json: Fixture.reviews(page: 2, ids: 21...25, totalPages: 2))
        app.router.path = [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 550)]

        let details = try #require(app.root.makeMovieDetailsViewModel(movieID: 550))
        await details.load()
        details.showReviews()
        #expect(app.router.path.last == .movieReviews(movieID: 550, movieTitle: "Fight Club"))

        let reviews = try #require(app.root.makeReviewsViewModel(movieID: 550))
        await reviews.loadIfNeeded()
        #expect(reviews.state == .loaded)
        #expect(reviews.reviews.first?.author == "Author 1")

        await reviews.loadNextPage()
        #expect(reviews.reviews.count == 25)
        #expect(!reviews.hasMorePages)
    }

    @Test func trailerNavigation() async throws {
        let app = App()
        await app.client.respond(to: .init("movie/550"), json: Fixture.details(id: 550, title: "Fight Club"))
        await app.client.respond(to: .init("movie/550/videos"), json: Fixture.videos)
        app.router.path = [.movieDetails(movieID: 550)]

        let details = try #require(app.root.makeMovieDetailsViewModel(movieID: 550))
        await details.load()
        details.showTrailers()
        #expect(app.router.path == [.movieDetails(movieID: 550), .movieTrailers(movieID: 550, movieTitle: "Fight Club")])

        let trailers = try #require(app.root.makeTrailersViewModel(movieID: 550))
        await trailers.load()
        guard case .loaded(let videos) = trailers.state else {
            Issue.record("Expected loaded trailers, got \(trailers.state)")
            return
        }
        // The Vimeo clip is dropped; the official trailer comes before the teaser.
        #expect(videos.map(\.id) == ["trailer", "teaser"])

        await trailers.select(videos[0])
        #expect(app.links.urls == [URL(string: "https://www.youtube.com/watch?v=BdJKm16Co6M")!])
        #expect(trailers.unavailableVideo == nil)

        app.goBack()
        #expect(app.router.path == [.movieDetails(movieID: 550)])
    }

    @Test func paginationAcrossFeatures() async throws {
        let app = App()
        await app.client.respond(to: .init("discover/movie", page: 1), json: Fixture.movies(page: 1, ids: 1...20, totalPages: 3))
        await app.client.respond(to: .init("discover/movie", page: 2), error: .timeout)
        await app.client.respond(to: .init("movie/7/reviews", page: 1), json: Fixture.reviews(page: 1, ids: 1...20, totalPages: 2))
        await app.client.respond(to: .init("movie/7/reviews", page: 2), json: Fixture.reviews(page: 2, ids: 15...30, totalPages: 2))

        // Movies: a failed page keeps the list, then a retry succeeds and appends.
        let movies = try #require(app.root.makeMovieListViewModel(genreID: 28))
        await movies.load()
        await movies.loadMoreIfNeeded(currentMovie: movies.movies[19])
        #expect(movies.paginationState == .failed(.timeout))
        #expect(movies.movies.count == 20)

        await app.client.respond(to: .init("discover/movie", page: 2), json: Fixture.movies(page: 2, ids: 21...40, totalPages: 3))
        await movies.loadNextPage()
        #expect(movies.paginationState == .idle)
        #expect(movies.movies.count == 40)
        #expect(movies.hasMorePages)

        // Reviews: an overlapping last page adds only new reviews, then pagination stops.
        let reviews = try #require(app.root.makeReviewsViewModel(movieID: 7))
        await reviews.load()
        await reviews.loadMoreIfNeeded(currentReview: reviews.reviews[19])
        #expect(reviews.reviews.count == 30)
        #expect(Set(reviews.reviews.map(\.id)).count == 30)
        #expect(!reviews.hasMorePages)

        await reviews.loadNextPage()
        #expect(await app.client.requestCount(path: "movie/7/reviews") == 2)
    }

    @Test func navigationAfterAPIFailures() async throws {
        let app = App()
        await app.client.respond(to: .init("genre/movie/list"), error: .noConnection)
        await app.client.respond(to: .init("discover/movie", page: 1), json: Fixture.movies(page: 1, ids: 1...5, totalPages: 1))
        await app.client.respond(to: .init("movie/2"), json: Fixture.details(id: 2, title: "Movie 2"))
        // movie/1 has no entry, so it fails with 404.

        // Genres fail, then recover on retry and navigation works.
        let genres = try #require(app.root.makeGenreViewModel())
        await genres.load()
        #expect(genres.state == .failed(.noConnection))
        #expect(app.router.path.isEmpty)

        await app.client.respond(to: .init("genre/movie/list"), json: Fixture.genres)
        await genres.load()
        genres.select(Genre(id: 28, name: "Action"))
        #expect(app.router.path == [.movies(genreID: 28, genreName: "Action")])

        // A movie whose details fail shows an error and cannot navigate further.
        let movies = try #require(app.root.makeMovieListViewModel(genreID: 28))
        await movies.load()
        movies.select(movies.movies[0])
        let failedDetails = try #require(app.root.makeMovieDetailsViewModel(movieID: 1))
        await failedDetails.load()
        #expect(failedDetails.state == .failed(.notFound))
        failedDetails.showReviews()
        failedDetails.showTrailers()
        #expect(app.router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 1)])

        // Going back and picking another movie works normally.
        app.goBack()
        movies.select(movies.movies[1])
        #expect(app.router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 2)])
        let details = try #require(app.root.makeMovieDetailsViewModel(movieID: 2))
        await details.load()
        guard case .loaded = details.state else {
            Issue.record("Expected loaded details, got \(details.state)")
            return
        }

        // Trailers and reviews failing does not affect the loaded details.
        let trailers = try #require(app.root.makeTrailersViewModel(movieID: 2))
        let reviews = try #require(app.root.makeReviewsViewModel(movieID: 2))
        await trailers.load()
        await reviews.load()
        #expect(trailers.state == .failed(.notFound))
        #expect(reviews.state == .failed(.notFound))
        guard case .loaded = details.state else {
            Issue.record("Details changed after section failures")
            return
        }
    }

    @Test func configurationFailureMakesNoScreens() {
        let root = CompositionRoot(networkClient: nil, startupError: .configuration, openURL: { _ in false })

        #expect(root.startupError == .configuration)
        #expect(root.makeGenreViewModel() == nil)
        #expect(root.makeMovieListViewModel(genreID: 28) == nil)
        #expect(root.makeMovieDetailsViewModel(movieID: 550) == nil)
    }
}
