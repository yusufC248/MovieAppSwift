//
//  MovieAppSwiftTests.swift
//  MovieAppSwiftTests
//
//  Created by Yusuf on 09/12/26.
//

import Foundation
import Testing
@testable import MovieAppSwift

struct AppConfigurationTests {

    private let validInfo: [String: Any] = [
        "APP_ENVIRONMENT": "development",
        "TMDB_BASE_URL": "https://api.themoviedb.org/3",
        "TMDB_ACCESS_TOKEN": "test-token"
    ]

    @Test func loadsValidConfiguration() throws {
        let configuration = try AppConfiguration(infoDictionary: validInfo)

        #expect(configuration.environment == .development)
        #expect(configuration.apiBaseURL == URL(string: "https://api.themoviedb.org/3"))
        #expect(configuration.apiAccessToken == "test-token")
    }

    @Test(arguments: ["APP_ENVIRONMENT", "TMDB_BASE_URL", "TMDB_ACCESS_TOKEN"])
    func throwsWhenKeyIsMissing(key: String) {
        var info = validInfo
        info.removeValue(forKey: key)

        #expect(throws: ConfigurationError.missingValue(key: key)) {
            try AppConfiguration(infoDictionary: info)
        }
    }

    @Test(arguments: ["", "   ", "$(TMDB_ACCESS_TOKEN)"])
    func treatsEmptyOrUnresolvedTokenAsMissing(token: String) {
        var info = validInfo
        info["TMDB_ACCESS_TOKEN"] = token

        #expect(throws: ConfigurationError.missingValue(key: "TMDB_ACCESS_TOKEN")) {
            try AppConfiguration(infoDictionary: info)
        }
    }

    @Test func throwsForUnknownEnvironment() {
        var info = validInfo
        info["APP_ENVIRONMENT"] = "staging"

        #expect(throws: ConfigurationError.invalidValue(key: "APP_ENVIRONMENT")) {
            try AppConfiguration(infoDictionary: info)
        }
    }

    @Test(arguments: ["https:", "http://api.themoviedb.org/3", "not a url"])
    func throwsForInvalidBaseURL(url: String) {
        var info = validInfo
        info["TMDB_BASE_URL"] = url

        #expect(throws: ConfigurationError.invalidValue(key: "TMDB_BASE_URL")) {
            try AppConfiguration(infoDictionary: info)
        }
    }

    @Test func appBundleProvidesConfiguration() throws {
        // Requires a local .env with TMDB_ACCESS_TOKEN. Checks the build-time injection chain.
        let configuration = try AppConfiguration.load(from: .main)

        #expect(configuration.apiBaseURL.absoluteString == "https://api.themoviedb.org/3")
        #expect(!configuration.apiAccessToken.isEmpty)
    }
}

struct AppErrorTests {

    @Test func everyCaseHasMessage() {
        let cases: [AppError] = [
            .configuration, .noConnection, .timeout, .unauthorized,
            .notFound, .rateLimited, .server, .invalidData, .unknown
        ]
        for error in cases {
            #expect(!error.message.isEmpty)
        }
    }
}

@MainActor
struct AppRouterTests {

    @Test func pushAppendsRoute() {
        let router = AppRouter()

        router.push(.movies(genreID: 28, genreName: "Action"))
        router.push(.movieDetails(movieID: 550))

        #expect(router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 550)])
    }

    @Test func ignoresPushOfRouteAlreadyOnTop() {
        let router = AppRouter()
        router.push(.movies(genreID: 28, genreName: "Action"))
        router.push(.movieDetails(movieID: 550))

        router.push(.movieDetails(movieID: 550))

        #expect(router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 550)])
    }

    @Test func allowsSameRouteDeeperInStack() {
        let router = AppRouter()
        router.push(.movieDetails(movieID: 550))
        router.push(.movieReviews(movieID: 550, movieTitle: "Fight Club"))

        router.push(.movieDetails(movieID: 550))

        #expect(router.path.count == 3)
    }

    @Test func backNavigationThroughPathBindingRemovesTopScreen() {
        let router = AppRouter()
        router.push(.movies(genreID: 28, genreName: "Action"))
        router.push(.movieDetails(movieID: 550))

        // The navigation stack's back button and swipe write a shorter path.
        router.path = Array(router.path.dropLast())

        #expect(router.path == [.movies(genreID: 28, genreName: "Action")])

        router.push(.movieDetails(movieID: 13))
        #expect(router.path == [.movies(genreID: 28, genreName: "Action"), .movieDetails(movieID: 13)])
    }
}
