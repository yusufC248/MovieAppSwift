//
//  MovieListView.swift
//  MovieAppSwift
//

import SwiftUI

struct MovieListView: View {

    @State private var viewModel: MovieListViewModel
    private let title: String

    init(title: String, viewModel: MovieListViewModel) {
        self.title = title
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .navigationTitle(title)
            .task { await viewModel.loadIfNeeded() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading movies…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded:
            List {
                ForEach(viewModel.movies) { movie in
                    Button {
                        viewModel.select(movie)
                    } label: {
                        MovieRow(movie: movie)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Shows movie details")
                    .onAppear {
                        Task { await viewModel.loadMoreIfNeeded(currentMovie: movie) }
                    }
                }
                PaginationFooter(
                    state: viewModel.paginationState,
                    hasMorePages: viewModel.hasMorePages,
                    loadNextPage: viewModel.loadNextPage
                )
            }
            .listStyle(.plain)

        case .empty:
            ContentUnavailableView {
                Label("No Movies", systemImage: "film.stack")
            } description: {
                Text("No movies were found in this genre.")
            } actions: {
                Button("Try Again") { Task { await viewModel.load() } }
            }

        case .failed(let error):
            ErrorStateView(error: error) {
                Task { await viewModel.load() }
            }
        }
    }

}

/// One movie: poster, title, release date and rating. Shared with search results.
struct MovieRow: View {

    let movie: Movie

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            poster
            VStack(alignment: .leading, spacing: 4) {
                Text(movie.title.isEmpty ? "Untitled" : movie.title)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(movie.releaseDate?.formatted(date: .abbreviated, time: .omitted) ?? "Release date unknown")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                rating
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .frame(maxHeight: .infinity)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var poster: some View {
        RemoteImage(url: movie.posterURL, placeholderSymbol: "film")
            .frame(width: 60, height: 90)
            .clipShape(.rect(cornerRadius: 6))
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var rating: some View {
        if let rating = movie.rating {
            Label(rating.formatted(.number.precision(.fractionLength(1))), systemImage: "star.fill")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .labelStyle(RatingLabelStyle())
                .accessibilityLabel("Rating \(rating.formatted(.number.precision(.fractionLength(1)))) out of 10")
        } else {
            Text("Not rated")
                .font(.subheadline)
                .foregroundStyle(.tertiary)
        }
    }
}

private struct RatingLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            configuration.icon.foregroundStyle(.yellow)
            configuration.title
        }
    }
}

#if DEBUG
private struct PreviewMovieRepository: MovieRepository {
    let result: Result<[Movie], AppError>

    func discoverMovies(genreID: Int, page: Int) async throws(AppError) -> MoviePage {
        let movies = try result.get()
        return MoviePage(movies: movies.map { movie in
            Movie(id: movie.id + page * 1000, title: movie.title, posterURL: nil,
                  releaseDate: movie.releaseDate, rating: movie.rating)
        }, page: page, totalPages: 3)
    }

    func fetchMovieDetails(movieID: Int) async throws(AppError) -> MovieDetails {
        throw .notFound
    }
}

private func previewList(_ result: Result<[Movie], AppError>) -> some View {
    NavigationStack {
        MovieListView(
            title: "Action",
            viewModel: MovieListViewModel(
                genreID: 28,
                discoverMovies: DiscoverMoviesByGenreUseCase(repository: PreviewMovieRepository(result: result)),
                onMovieSelected: { _ in }
            )
        )
    }
}

#Preview("Loaded") {
    previewList(.success((1...10).map {
        Movie(id: $0, title: "Movie \($0)", posterURL: nil, releaseDate: .now, rating: $0.isMultiple(of: 3) ? nil : 7.4)
    }))
}

#Preview("Empty") {
    previewList(.success([]))
}

#Preview("Error") {
    previewList(.failure(.noConnection))
}
#endif
