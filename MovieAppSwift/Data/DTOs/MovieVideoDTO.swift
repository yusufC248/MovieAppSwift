//
//  MovieVideoDTO.swift
//  MovieAppSwift
//

nonisolated struct MovieVideoDTO: Decodable, Equatable, Sendable {
    let id: String
    let name: String?
    let key: String?
    let site: String?
    let type: String?
    let official: Bool?
    /// ISO 8601, such as "2014-10-02T19:20:22.000Z".
    let publishedAt: String?
}

nonisolated struct MovieVideoListDTO: Decodable, Equatable, Sendable {
    let id: Int?
    let results: [MovieVideoDTO]
}

nonisolated extension MovieVideoDTO {

    func toDomain() -> MovieVideo {
        MovieVideo(
            id: id,
            name: MovieDTO.nonEmpty(name) ?? "",
            key: MovieDTO.nonEmpty(key) ?? "",
            site: MovieDTO.nonEmpty(site) ?? "",
            type: MovieDTO.nonEmpty(type) ?? "",
            isOfficial: official ?? false,
            publishedAt: publishedAt.flatMap(ReviewDTO.parseTimestamp)
        )
    }
}
