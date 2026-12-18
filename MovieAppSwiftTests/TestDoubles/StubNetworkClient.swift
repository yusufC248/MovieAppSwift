//
//  StubNetworkClient.swift
//  MovieAppSwiftTests
//

import Foundation
@testable import MovieAppSwift

/// Returns a canned JSON body (decoded with the app's real decoder) or a canned error,
/// and records every endpoint it was asked for.
actor StubNetworkClient: NetworkClient {

    private let result: Result<Data, NetworkError>
    private(set) var requestedEndpoints: [Endpoint] = []

    init(json: String) {
        result = .success(Data(json.utf8))
    }

    init(error: NetworkError) {
        result = .failure(error)
    }

    func get<Response: Decodable & Sendable>(
        _ endpoint: Endpoint,
        as type: Response.Type
    ) async throws(NetworkError) -> Response {
        requestedEndpoints.append(endpoint)
        let data = try result.get()
        do {
            return try URLSessionNetworkClient.makeDecoder().decode(Response.self, from: data)
        } catch {
            throw .decodingFailed
        }
    }
}
