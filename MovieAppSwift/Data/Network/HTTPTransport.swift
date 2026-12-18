//
//  HTTPTransport.swift
//  MovieAppSwift
//

import Foundation

/// Sends a request and returns the raw response. `URLSession` is the production
/// implementation; tests substitute a stub.
nonisolated protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse)
}

nonisolated extension URLSession: HTTPTransport {
    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        try await data(for: request)
    }
}
