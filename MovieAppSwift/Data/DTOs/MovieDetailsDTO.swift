//
//  MovieDetailsDTO.swift
//  MovieAppSwift
//

nonisolated struct MovieDetailsDTO: Decodable, Equatable, Sendable {
    let id: Int
    let title: String?
    let originalTitle: String?
    let overview: String?
    let posterPath: String?
    let backdropPath: String?
    /// "yyyy-MM-dd", or an empty string when TMDB has no date.
    let releaseDate: String?
    let voteAverage: Double?
    let voteCount: Int?
    let genres: [GenreDTO]?
    /// Minutes. TMDB sends 0 or null when unknown.
    let runtime: Int?
    let status: String?
}

nonisolated extension MovieDetailsDTO {

    func toDomain() -> MovieDetails {
        MovieDetails(
            id: id,
            title: MovieDTO.nonEmpty(title) ?? MovieDTO.nonEmpty(originalTitle) ?? "",
            overview: MovieDTO.nonEmpty(overview),
            posterURL: TMDBImage.posterURL(path: posterPath, size: "w342"),
            backdropURL: TMDBImage.backdropURL(path: backdropPath),
            releaseDate: releaseDate.flatMap(MovieDTO.parseReleaseDate),
            rating: (voteCount ?? 0) > 0 ? voteAverage : nil,
            genres: (genres ?? []).map { $0.toDomain() },
            runtime: runtime.flatMap { $0 > 0 ? $0 : nil },
            status: MovieDTO.nonEmpty(status)
        )
    }
}
