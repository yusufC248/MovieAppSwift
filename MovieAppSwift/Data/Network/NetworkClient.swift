//
//  NetworkClient.swift
//  MovieAppSwift
//

import Foundation

/// Performs authorized GET requests against the API and decodes JSON responses.
nonisolated protocol NetworkClient: Sendable {
    func get<Response: Decodable & Sendable>(
        _ endpoint: Endpoint,
        as type: Response.Type
    ) async throws(NetworkError) -> Response
}

nonisolated final class URLSessionNetworkClient: NetworkClient {

    private let configuration: NetworkConfiguration
    private let transport: any HTTPTransport

    init(configuration: NetworkConfiguration, transport: any HTTPTransport = URLSession.shared) {
        self.configuration = configuration
        self.transport = transport
    }

    /// Runs off the caller's actor so request work and JSON decoding never block the main thread.
    @concurrent
    func get<Response: Decodable & Sendable>(
        _ endpoint: Endpoint,
        as type: Response.Type
    ) async throws(NetworkError) -> Response {
        let request = try makeRequest(for: endpoint)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await transport.send(request)
        } catch let error as URLError {
            throw NetworkError(urlError: error)
        } catch is CancellationError {
            throw .cancelled
        } catch {
            throw .unknown
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw .invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw NetworkError(statusCode: httpResponse.statusCode)
        }

        do {
            return try Self.makeDecoder().decode(Response.self, from: data)
        } catch {
            throw .decodingFailed
        }
    }

    func makeRequest(for endpoint: Endpoint) throws(NetworkError) -> URLRequest {
        let url = configuration.baseURL.appending(path: endpoint.path)
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw .invalidURL
        }
        if !endpoint.queryItems.isEmpty {
            // `queryItems` leaves "&", "=" and "+" unescaped, which splits or alters values.
            components.percentEncodedQueryItems = endpoint.queryItems.map { item in
                URLQueryItem(name: Self.percentEncode(item.name), value: item.value.map(Self.percentEncode))
            }
        }
        guard let finalURL = components.url else {
            throw .invalidURL
        }

        var request = URLRequest(url: finalURL, timeoutInterval: configuration.timeout)
        request.httpMethod = "GET"
        request.setValue("Bearer \(configuration.accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private static let queryValueAllowed: CharacterSet = {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=+?#")
        return allowed
    }()

    private static func percentEncode(_ string: String) -> String {
        string.addingPercentEncoding(withAllowedCharacters: queryValueAllowed) ?? string
    }

    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }
}
