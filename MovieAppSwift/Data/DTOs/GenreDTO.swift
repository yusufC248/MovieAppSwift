//
//  GenreDTO.swift
//  MovieAppSwift
//

nonisolated struct GenreDTO: Decodable, Equatable, Sendable {
    let id: Int
    let name: String
}

nonisolated struct GenreListResponseDTO: Decodable, Equatable, Sendable {
    let genres: [GenreDTO]
}

nonisolated extension GenreDTO {
    func toDomain() -> Genre {
        Genre(id: id, name: name)
    }
}
