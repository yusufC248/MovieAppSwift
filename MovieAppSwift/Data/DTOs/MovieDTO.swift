//
//  MovieDTO.swift
//  MovieAppSwift
//

import Foundation

nonisolated struct MovieDTO: Decodable, Equatable, Sendable {
    let id: Int
    let title: String?
    let originalTitle: String?
    let posterPath: String?
    /// "yyyy-MM-dd", or an empty string when TMDB has no date.
    let releaseDate: String?
    let voteAverage: Double?
    let voteCount: Int?
}

nonisolated struct MoviePageDTO: Decodable, Equatable, Sendable {
    let page: Int
    let results: [MovieDTO]
    let totalPages: Int
    let totalResults: Int
}

nonisolated extension MovieDTO {

    func toDomain() -> Movie {
        Movie(
            id: id,
            title: Self.nonEmpty(title) ?? Self.nonEmpty(originalTitle) ?? "",
            posterURL: TMDBImage.posterURL(path: posterPath),
            releaseDate: releaseDate.flatMap(Self.parseReleaseDate),
            rating: (voteCount ?? 0) > 0 ? voteAverage : nil
        )
    }

    /// Parses a calendar date in the user's time zone, so it shows as the same day.
    static func parseReleaseDate(_ string: String) -> Date? {
        let style = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        return try? style.parse(string)
    }

    /// Trims the string and treats a blank one as missing.
    static func nonEmpty(_ string: String?) -> String? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}

nonisolated extension MoviePageDTO {

    /// TMDB rejects page numbers above 500, whatever `total_pages` says.
    static let maxPage = 500

    func toDomain() -> MoviePage {
        MoviePage(
            movies: results.map { $0.toDomain() },
            page: page,
            totalPages: min(totalPages, Self.maxPage)
        )
    }
}
