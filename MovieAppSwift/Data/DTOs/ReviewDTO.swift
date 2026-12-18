//
//  ReviewDTO.swift
//  MovieAppSwift
//

import Foundation

nonisolated struct ReviewDTO: Decodable, Equatable, Sendable {

    nonisolated struct AuthorDetailsDTO: Decodable, Equatable, Sendable {
        let name: String?
        let username: String?
        let rating: Double?
    }

    let id: String
    let author: String?
    let authorDetails: AuthorDetailsDTO?
    let content: String?
    /// ISO 8601, such as "2017-02-13T23:16:19.538Z".
    let createdAt: String?
}

nonisolated struct ReviewPageDTO: Decodable, Equatable, Sendable {
    let id: Int?
    let page: Int
    let results: [ReviewDTO]
    let totalPages: Int
    let totalResults: Int
}

nonisolated extension ReviewDTO {

    func toDomain() -> Review {
        Review(
            id: id,
            author: MovieDTO.nonEmpty(authorDetails?.name)
                ?? MovieDTO.nonEmpty(author)
                ?? MovieDTO.nonEmpty(authorDetails?.username)
                ?? "",
            content: MovieDTO.nonEmpty(content),
            rating: authorDetails?.rating,
            createdAt: createdAt.flatMap(Self.parseTimestamp)
        )
    }

    /// Accepts timestamps with or without fractional seconds.
    static func parseTimestamp(_ string: String) -> Date? {
        let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        return (try? fractional.parse(string)) ?? (try? Date.ISO8601FormatStyle().parse(string))
    }
}

nonisolated extension ReviewPageDTO {

    func toDomain() -> ReviewPage {
        ReviewPage(
            reviews: results.map { $0.toDomain() },
            page: page,
            totalPages: min(totalPages, MoviePageDTO.maxPage)
        )
    }
}
