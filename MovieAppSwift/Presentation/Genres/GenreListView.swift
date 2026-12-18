//
//  GenreListView.swift
//  MovieAppSwift
//

import SwiftUI

/// The home screen: the official genres, and a search field that finds both
/// genres (by name, on device) and movies (by title, through TMDB).
struct GenreListView: View {

    @State private var viewModel: GenreViewModel
    @State private var searchViewModel: MovieSearchViewModel
    @State private var searchText: String

    init(viewModel: GenreViewModel, searchViewModel: MovieSearchViewModel, initialSearchText: String = "") {
        _viewModel = State(initialValue: viewModel)
        _searchViewModel = State(initialValue: searchViewModel)
        _searchText = State(initialValue: initialSearchText)
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        Group {
            if isSearching {
                searchResults
            } else {
                genreContent
            }
        }
        .navigationTitle("Genres")
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search genres or movies"
        )
        .autocorrectionDisabled()
        .task { await viewModel.loadIfNeeded() }
        // Restarts on every change, cancelling the previous search while it waits out the debounce.
        .task(id: searchText) { await searchViewModel.search(searchText) }
    }

    // MARK: Genres

    @ViewBuilder
    private var genreContent: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading genres…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded(let genres):
            List(genres) { genre in
                genreRow(genre)
            }

        case .empty:
            ContentUnavailableView {
                Label("No Genres", systemImage: "film")
            } description: {
                Text("No movie genres are available right now.")
            } actions: {
                Button("Try Again") { Task { await viewModel.load() } }
            }

        case .failed(let error):
            ErrorStateView(error: error) {
                Task { await viewModel.load() }
            }
        }
    }

    private func genreRow(_ genre: Genre) -> some View {
        Button {
            viewModel.select(genre)
        } label: {
            HStack {
                Text(genre.name)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Shows movies in this genre")
    }

    // MARK: Search

    @ViewBuilder
    private var searchResults: some View {
        let matchingGenres = viewModel.genres(matching: searchText)

        if matchingGenres.isEmpty && searchViewModel.state == .empty {
            ContentUnavailableView.search(text: searchText)
        } else {
            List {
                if !matchingGenres.isEmpty {
                    Section("Genres") {
                        ForEach(matchingGenres) { genre in
                            genreRow(genre)
                        }
                    }
                }

                Section("Movies") {
                    movieResults
                }
            }
            .listStyle(.plain)
        }
    }

    @ViewBuilder
    private var movieResults: some View {
        switch searchViewModel.state {
        case .idle, .loading:
            ProgressView()
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowSeparator(.hidden)

        case .loaded:
            ForEach(searchViewModel.movies) { movie in
                Button {
                    searchViewModel.select(movie)
                } label: {
                    MovieRow(movie: movie)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows movie details")
                .onAppear {
                    Task { await searchViewModel.loadMoreIfNeeded(currentMovie: movie) }
                }
            }
            PaginationFooter(
                state: searchViewModel.paginationState,
                hasMorePages: searchViewModel.hasMorePages,
                loadNextPage: searchViewModel.loadNextPage
            )

        case .empty:
            Text("No movies match \"\(searchViewModel.query)\".")
                .font(.subheadline)
                .foregroundStyle(.secondary)

        case .failed(let error):
            InlineErrorView(error: error) {
                Task { await searchViewModel.retry() }
            }
            .listRowSeparator(.hidden)
        }
    }
}

#if DEBUG
private struct PreviewRepository: GenreRepository, MovieSearchRepository {
    let result: Result<[Genre], AppError>

    func fetchMovieGenres() async throws(AppError) -> [Genre] {
        try result.get()
    }

    func searchMovies(query: String, page: Int) async throws(AppError) -> MoviePage {
        MoviePage(movies: (1...5).map {
            Movie(id: $0, title: "\(query.capitalized) \($0)", posterURL: nil, releaseDate: .now, rating: 7)
        }, page: page, totalPages: 1)
    }
}

private func previewList(_ result: Result<[Genre], AppError>) -> some View {
    let repository = PreviewRepository(result: result)
    return NavigationStack {
        GenreListView(
            viewModel: GenreViewModel(
                getMovieGenres: GetMovieGenresUseCase(repository: repository),
                onGenreSelected: { _ in }
            ),
            searchViewModel: MovieSearchViewModel(
                searchMovies: SearchMoviesUseCase(repository: repository),
                onMovieSelected: { _ in }
            )
        )
    }
}

#Preview("Loaded") {
    previewList(.success([Genre(id: 28, name: "Action"), Genre(id: 35, name: "Comedy"), Genre(id: 18, name: "Drama")]))
}

#Preview("Empty") {
    previewList(.success([]))
}

#Preview("Error") {
    previewList(.failure(.noConnection))
}
#endif
