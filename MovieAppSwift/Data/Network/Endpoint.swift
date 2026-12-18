//
//  Endpoint.swift
//  MovieAppSwift
//

import Foundation

/// A GET request relative to the API base URL.
nonisolated struct Endpoint: Equatable, Sendable {

    let path: String
    let queryItems: [URLQueryItem]

    init(path: String, queryItems: [URLQueryItem] = []) {
        self.path = path
        self.queryItems = queryItems
    }
}
