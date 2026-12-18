//
//  RoutingStubNetworkClient.swift
//  MovieAppSwiftTests
//

import Foundation
@testable import MovieAppSwift

/// Answers each request from a table keyed by path and page, so one client can stand in
/// for the whole TMDB API in a flow. Answers can be changed mid-test to simulate a
/// failure followed by a recovery. Requests with no entry fail with `.notFound`.
actor RoutingStubNetworkClient: NetworkClient {

    struct Route: Hashable {
        let path: String
        let page: Int?

        init(_ path: String, page: Int? = nil) {
            self.path = path
            self.page = page
        }
    }

    private var responses: [Route: Result<String, NetworkError>] = [:]
    private(set) var requestedEndpoints: [Endpoint] = []

    func respond(to route: Route, json: String) {
        responses[route] = .success(json)
    }

    func respond(to route: Route, error: NetworkError) {
        responses[route] = .failure(error)
    }

    func requestCount(path: String) -> Int {
        requestedEndpoints.filter { $0.path == path }.count
    }

    func get<Response: Decodable & Sendable>(
        _ endpoint: Endpoint,
        as type: Response.Type
    ) async throws(NetworkError) -> Response {
        requestedEndpoints.append(endpoint)
        let page = endpoint.queryItems.first { $0.name == "page" }?.value.flatMap(Int.init)
        let response = responses[Route(endpoint.path, page: page)] ?? .failure(.notFound)
        let json = try response.get()
        do {
            return try URLSessionNetworkClient.makeDecoder().decode(Response.self, from: Data(json.utf8))
        } catch {
            throw .decodingFailed
        }
    }
}
