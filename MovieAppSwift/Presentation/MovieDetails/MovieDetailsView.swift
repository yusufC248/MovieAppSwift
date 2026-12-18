//
//  MovieDetailsView.swift
//  MovieAppSwift
//

import SwiftUI

struct MovieDetailsView: View {

    @State private var viewModel: MovieDetailsViewModel
    @State private var trailersViewModel: MovieTrailersViewModel
    @State private var reviewsViewModel: MovieReviewsViewModel

    /// The trailer and review view models feed the preview sections; they load
    /// alongside the details so each section fails or empties on its own.
    init(
        viewModel: MovieDetailsViewModel,
        trailersViewModel: MovieTrailersViewModel,
        reviewsViewModel: MovieReviewsViewModel
    ) {
        _viewModel = State(initialValue: viewModel)
        _trailersViewModel = State(initialValue: trailersViewModel)
        _reviewsViewModel = State(initialValue: reviewsViewModel)
    }

    var body: some View {
        content
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.loadIfNeeded() }
            .task { await trailersViewModel.loadIfNeeded() }
            .task { await reviewsViewModel.loadIfNeeded() }
            .videoUnavailableAlert(trailersViewModel)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading details…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded(let details):
            MovieDetailsContent(
                details: details,
                trailersViewModel: trailersViewModel,
                reviewsViewModel: reviewsViewModel,
                showTrailers: viewModel.showTrailers,
                showReviews: viewModel.showReviews
            )
            .navigationTitle(details.displayTitle)

        case .failed(let error):
            ErrorStateView(error: error) {
                Task { await viewModel.load() }
            }
        }
    }
}

private struct MovieDetailsContent: View {

    /// The details screen previews this many trailers and reviews before "See All".
    static let previewCount = 2

    let details: MovieDetails
    let trailersViewModel: MovieTrailersViewModel
    let reviewsViewModel: MovieReviewsViewModel
    let showTrailers: () -> Void
    let showReviews: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                backdrop
                header
                    .padding(.horizontal)
                if !details.genres.isEmpty {
                    genres
                }
                overview
                    .padding(.horizontal)
                facts
                    .padding(.horizontal)
                trailersSection
                    .padding(.horizontal)
                reviewsSection
                    .padding(.horizontal)
            }
            .padding(.bottom, 24)
        }
    }

    // MARK: Sections

    private var backdrop: some View {
        RemoteImage(url: details.backdropURL, placeholderSymbol: "photo")
            .frame(maxWidth: .infinity)
            .aspectRatio(16 / 9, contentMode: .fit)
            .clipped()
            .accessibilityHidden(true)
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 16) {
            RemoteImage(url: details.posterURL, placeholderSymbol: "film")
                .frame(width: 100, height: 150)
                .clipShape(.rect(cornerRadius: 8))
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 6) {
                Text(details.displayTitle)
                    .font(.title2.bold())
                    .fixedSize(horizontal: false, vertical: true)
                Text(details.releaseDate?.formatted(date: .long, time: .omitted) ?? "Release date unknown")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                rating
            }
        }
    }

    @ViewBuilder
    private var rating: some View {
        if let rating = details.rating {
            let value = rating.formatted(.number.precision(.fractionLength(1)))
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(.yellow)
                Text("\(value) / 10")
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rating \(value) out of 10")
        } else {
            Text("Not rated")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
        }
    }

    private var genres: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(details.genres) { genre in
                    Text(genre.name)
                        .font(.footnote.weight(.medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.quaternary, in: .capsule)
                }
            }
            .padding(.horizontal)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Genres: \(details.genres.map(\.name).formatted(.list(type: .and)))")
    }

    private var overview: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Overview")
                .font(.headline)
            Text(details.overview ?? "No overview is available.")
                .font(.body)
                .foregroundStyle(details.overview == nil ? .secondary : .primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var facts: some View {
        VStack(spacing: 0) {
            LabeledContent("Runtime", value: details.runtime.map(Self.formatRuntime) ?? "Unknown")
                .padding(.vertical, 10)
            Divider()
            LabeledContent("Status", value: details.status ?? "Unknown")
                .padding(.vertical, 10)
        }
    }

    private var trailersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Trailers", showAll: trailersViewModel.hasVideos ? showTrailers : nil)

            switch trailersViewModel.state {
            case .idle, .loading:
                sectionProgress
            case .loaded(let videos):
                ForEach(videos.prefix(Self.previewCount)) { video in
                    Button {
                        Task { await trailersViewModel.select(video) }
                    } label: {
                        VideoRow(video: video)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens on YouTube")
                }
            case .empty:
                sectionMessage("No trailers are available for this movie.")
            case .failed(let error):
                InlineErrorView(error: error) {
                    Task { await trailersViewModel.load() }
                }
            }
        }
    }

    private var reviewsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Reviews", showAll: reviewsViewModel.state == .loaded ? showReviews : nil)

            switch reviewsViewModel.state {
            case .idle, .loading:
                sectionProgress
            case .loaded:
                ForEach(reviewsViewModel.reviews.prefix(Self.previewCount)) { review in
                    ReviewRow(review: review, isExpandable: false)
                    if review.id != reviewsViewModel.reviews.prefix(Self.previewCount).last?.id {
                        Divider()
                    }
                }
            case .empty:
                sectionMessage("No one has reviewed this movie yet.")
            case .failed(let error):
                InlineErrorView(error: error) {
                    Task { await reviewsViewModel.load() }
                }
            }
        }
    }

    private func sectionHeader(_ title: String, showAll: (() -> Void)?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let showAll {
                Button("See All", action: showAll)
                    .font(.subheadline)
                    .accessibilityLabel("See all \(title.lowercased())")
            }
        }
    }

    private var sectionProgress: some View {
        ProgressView()
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }

    private func sectionMessage(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
    }

    /// 139 minutes becomes "2 hr, 19 min".
    private static func formatRuntime(_ minutes: Int) -> String {
        Duration.seconds(minutes * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
    }
}

private extension MovieDetails {
    var displayTitle: String { title.isEmpty ? "Untitled" : title }
}

#if DEBUG
private struct PreviewMovieRepository: MovieRepository, VideoRepository, ReviewRepository {
    let result: Result<MovieDetails, AppError>

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        MoviePage(movies: [], page: page, totalPages: 0)
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        try result.get()
    }

    func fetchMovieVideos(movieID: Int) async throws(AppError) -> [MovieVideo] {
        [MovieVideo(id: "1", name: "Official Trailer", key: "BdJKm16Co6M", site: "YouTube",
                    type: "Trailer", isOfficial: true, publishedAt: .now)]
    }

    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        ReviewPage(reviews: [
            Review(id: "a", author: "Goddard", content: "Pretty awesome movie. It shows what one crazy guy can do.",
                   rating: 9, createdAt: .now)
        ], page: 1, totalPages: 1)
    }
}

private func previewDetails(_ result: Result<MovieDetails, AppError>) -> some View {
    let repository = PreviewMovieRepository(result: result)
    return NavigationStack {
        MovieDetailsView(
            viewModel: MovieDetailsViewModel(
                movieID: 550,
                getMovieDetails: GetMovieDetailsUseCase(repository: repository)
            ),
            trailersViewModel: MovieTrailersViewModel(
                movieID: 550,
                getMovieVideos: GetMovieVideosUseCase(repository: repository),
                openURL: { _ in true }
            ),
            reviewsViewModel: MovieReviewsViewModel(
                movieID: 550,
                getMovieReviews: GetMovieReviewsUseCase(repository: repository)
            )
        )
    }
}

#Preview("Complete") {
    previewDetails(.success(MovieDetails(
        id: 550, title: "Fight Club",
        overview: "A ticking-time-bomb insomniac and a slippery soap salesman channel primal male aggression into a shocking new form of therapy.",
        posterURL: nil, backdropURL: nil, releaseDate: .now, rating: 8.4,
        genres: [Genre(id: 18, name: "Drama"), Genre(id: 53, name: "Thriller")],
        runtime: 139, status: "Released"
    )))
}

#Preview("Missing information") {
    previewDetails(.success(MovieDetails(
        id: 1, title: "", overview: nil, posterURL: nil, backdropURL: nil,
        releaseDate: nil, rating: nil, genres: [], runtime: nil, status: nil
    )))
}

#Preview("Error") {
    previewDetails(.failure(.notFound))
}
#endif
