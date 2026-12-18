//
//  CompositionRoot.swift
//  MovieAppSwift
//
//  Created by Yusuf on 09/12/26.
//

import Foundation
import OSLog
import SwiftUI
import UIKit

/// Builds and owns the app's object graph. All dependencies are created here
/// and passed down through initializers (manual constructor injection).
@MainActor
final class CompositionRoot {

    let router: AppRouter
    let startupError: AppError?

    /// `nil` only when configuration failed.
    private let genreRepository: DefaultGenreRepository?
    /// Serves movies, details, reviews and videos. `nil` only when configuration failed.
    private let movieRepository: DefaultMovieRepository?
    /// Opens an external link and reports whether the system accepted it.
    private let openURL: (URL) async -> Bool

    private static let logger = Logger(subsystem: "com.yusuf.movieappswift", category: "Configuration")

    /// - Parameter networkClient: Shared by every remote data source. `nil` when configuration failed.
    init(
        router: AppRouter = AppRouter(),
        networkClient: (any NetworkClient)?,
        startupError: AppError? = nil,
        openURL: @escaping (URL) async -> Bool
    ) {
        self.router = router
        self.startupError = startupError
        self.openURL = openURL
        genreRepository = networkClient.map { DefaultGenreRepository(remoteDataSource: GenreRemoteDataSource(client: $0)) }
        movieRepository = networkClient.map { DefaultMovieRepository(remoteDataSource: MovieRemoteDataSource(client: $0)) }
    }

    /// The app's real graph: configuration from the bundle, URLSession networking,
    /// and links opened by the system.
    convenience init(bundle: Bundle = .main) {
        Self.configureImageCache()

        let configuration: AppConfiguration?
        let startupError: AppError?
        do {
            configuration = try AppConfiguration.load(from: bundle)
            startupError = nil
        } catch {
            // Logs only the key name, never a value.
            Self.logger.error("Configuration failed: \(String(describing: error), privacy: .public)")
            configuration = nil
            startupError = .configuration
        }

        let networkClient = configuration.map { configuration in
            URLSessionNetworkClient(
                configuration: NetworkConfiguration(
                    baseURL: configuration.apiBaseURL,
                    accessToken: configuration.apiAccessToken
                )
            )
        }
        self.init(
            networkClient: networkClient,
            startupError: startupError,
            openURL: { url in await UIApplication.shared.open(url) }
        )
        #if DEBUG
        router.path = DebugLaunchOptions.startRoutes
        #endif
    }

    @ViewBuilder
    func makeRootView() -> some View {
        if let genreViewModel = makeGenreViewModel(), let searchViewModel = makeMovieSearchViewModel() {
            RootView(
                router: router,
                root: GenreListView(
                    viewModel: genreViewModel,
                    searchViewModel: searchViewModel,
                    initialSearchText: initialSearchText
                )
            ) { [self] route in
                makeDestination(for: route)
            }
        } else {
            ErrorStateView(error: startupError ?? .configuration)
        }
    }

    private var initialSearchText: String {
        #if DEBUG
        DebugLaunchOptions.searchText
        #else
        ""
        #endif
    }

    /// `AsyncImage` loads through `URLSession.shared`, which caches in `URLCache.shared`.
    /// The default cache is small, so posters scrolled past would download again.
    private static func configureImageCache() {
        URLCache.shared = URLCache(memoryCapacity: 50 * 1024 * 1024, diskCapacity: 200 * 1024 * 1024)
    }

    // MARK: - Screens

    @ViewBuilder
    private func makeDestination(for route: AppRoute) -> some View {
        switch route {
        case .movies(let genreID, let genreName):
            if let viewModel = makeMovieListViewModel(genreID: genreID) {
                MovieListView(title: genreName, viewModel: viewModel)
            }
        case .movieDetails(let movieID):
            if let viewModel = makeMovieDetailsViewModel(movieID: movieID),
               let trailersViewModel = makeTrailersViewModel(movieID: movieID),
               let reviewsViewModel = makeReviewsViewModel(movieID: movieID) {
                MovieDetailsView(
                    viewModel: viewModel,
                    trailersViewModel: trailersViewModel,
                    reviewsViewModel: reviewsViewModel
                )
            }
        case .movieReviews(let movieID, let movieTitle):
            if let viewModel = makeReviewsViewModel(movieID: movieID) {
                MovieReviewsView(movieTitle: movieTitle, viewModel: viewModel)
            }
        case .movieTrailers(let movieID, let movieTitle):
            if let viewModel = makeTrailersViewModel(movieID: movieID) {
                MovieTrailersView(movieTitle: movieTitle, viewModel: viewModel)
            }
        }
    }

    // MARK: - View models
    // Each returns `nil` only when configuration failed, and then no screen is reachable.

    func makeGenreViewModel() -> GenreViewModel? {
        guard let genreRepository else { return nil }
        return GenreViewModel(
            getMovieGenres: GetMovieGenresUseCase(repository: genreRepository),
            onGenreSelected: { [router] genre in
                router.push(.movies(genreID: genre.id, genreName: genre.name))
            }
        )
    }

    func makeMovieSearchViewModel() -> MovieSearchViewModel? {
        guard let movieRepository else { return nil }
        return MovieSearchViewModel(
            searchMovies: SearchMoviesUseCase(repository: movieRepository),
            onMovieSelected: { [router] movie in
                router.push(.movieDetails(movieID: movie.id))
            }
        )
    }

    func makeMovieListViewModel(genreID: Int) -> MovieListViewModel? {
        guard let movieRepository else { return nil }
        return MovieListViewModel(
            genreID: genreID,
            discoverMovies: DiscoverMoviesByGenreUseCase(repository: movieRepository),
            onMovieSelected: { [router] movie in
                router.push(.movieDetails(movieID: movie.id))
            }
        )
    }

    func makeMovieDetailsViewModel(movieID: Int) -> MovieDetailsViewModel? {
        guard let movieRepository else { return nil }
        return MovieDetailsViewModel(
            movieID: movieID,
            getMovieDetails: GetMovieDetailsUseCase(repository: movieRepository),
            onShowReviews: { [router] details in
                router.push(.movieReviews(movieID: details.id, movieTitle: details.title))
            },
            onShowTrailers: { [router] details in
                router.push(.movieTrailers(movieID: details.id, movieTitle: details.title))
            }
        )
    }

    func makeReviewsViewModel(movieID: Int) -> MovieReviewsViewModel? {
        guard let movieRepository else { return nil }
        return MovieReviewsViewModel(movieID: movieID, getMovieReviews: GetMovieReviewsUseCase(repository: movieRepository))
    }

    func makeTrailersViewModel(movieID: Int) -> MovieTrailersViewModel? {
        guard let movieRepository else { return nil }
        return MovieTrailersViewModel(
            movieID: movieID,
            getMovieVideos: GetMovieVideosUseCase(repository: movieRepository),
            openURL: openURL
        )
    }
}
