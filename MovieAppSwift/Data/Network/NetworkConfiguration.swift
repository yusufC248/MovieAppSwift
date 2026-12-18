//
//  NetworkConfiguration.swift
//  MovieAppSwift
//

import Foundation

/// Settings every API request shares: where to send it, how to authorize it,
/// and how long to wait for it.
nonisolated struct NetworkConfiguration: Equatable, Sendable {

    static let defaultTimeout: TimeInterval = 15

    let baseURL: URL
    /// TMDB API Read Access Token, sent as a Bearer token.
    let accessToken: String
    let timeout: TimeInterval

    init(baseURL: URL, accessToken: String, timeout: TimeInterval = NetworkConfiguration.defaultTimeout) {
        self.baseURL = baseURL
        self.accessToken = accessToken
        self.timeout = timeout
    }
}
