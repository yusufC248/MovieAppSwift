//
//  GenreViewModel.swift
//  MovieAppSwift
//

import Foundation
import Observation

@Observable
final class GenreViewModel {

    enum State: Equatable {
        case idle
        case loading
        case loaded([Genre])
        case empty
        case failed(AppError)
    }

    private(set) var state: State = .idle

    private let getMovieGenres: GetMovieGenresUseCase
    private let onGenreSelected: (Genre) -> Void

    init(getMovieGenres: GetMovieGenresUseCase, onGenreSelected: @escaping (Genre) -> Void) {
        self.getMovieGenres = getMovieGenres
        self.onGenreSelected = onGenreSelected
    }

    /// Loads once. Later calls, such as the view reappearing, keep the current state.
    func loadIfNeeded() async {
        guard state == .idle else { return }
        await load()
    }

    func load() async {
        guard state != .loading else { return }
        state = .loading

        do {
            let genres = try await getMovieGenres.execute()
            state = genres.isEmpty ? .empty : .loaded(genres)
        } catch {
            // A cancelled load (the view went away) is not a user-facing error.
            if Task.isCancelled {
                state = .idle
                return
            }
            state = .failed(error)
        }
    }

    /// Loaded genres whose name contains `query`, ignoring case and accents.
    /// A blank query matches every genre.
    func genres(matching query: String) -> [Genre] {
        guard case .loaded(let genres) = state else { return [] }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return genres }
        return genres.filter { $0.name.localizedStandardContains(trimmed) }
    }

    func select(_ genre: Genre) {
        onGenreSelected(genre)
    }
}
