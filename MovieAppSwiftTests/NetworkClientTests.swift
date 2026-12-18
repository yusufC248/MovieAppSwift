//
//  NetworkClientTests.swift
//  MovieAppSwiftTests
//

import Foundation
import Testing
@testable import MovieAppSwift

// MARK: - Test doubles

private actor StubTransport: HTTPTransport {

    enum Outcome {
        case response(statusCode: Int, body: Data)
        case nonHTTPResponse
        case failure(any Error)
    }

    private let outcome: Outcome
    private(set) var receivedRequests: [URLRequest] = []

    init(_ outcome: Outcome) {
        self.outcome = outcome
    }

    func send(_ request: URLRequest) async throws -> (Data, URLResponse) {
        receivedRequests.append(request)
        let url = request.url ?? URL(string: "https://example.com")!
        switch outcome {
        case let .response(statusCode, body):
            let response = HTTPURLResponse(url: url, statusCode: statusCode, httpVersion: nil, headerFields: nil)!
            return (body, response)
        case .nonHTTPResponse:
            let response = URLResponse(url: url, mimeType: nil, expectedContentLength: 0, textEncodingName: nil)
            return (Data(), response)
        case let .failure(error):
            throw error
        }
    }
}

private struct SampleResponse: Decodable, Equatable, Sendable {
    let id: Int
    let originalTitle: String
}

private let validJSON = Data(#"{"id": 550, "original_title": "Fight Club"}"#.utf8)

private func makeClient(
    _ transport: StubTransport,
    token: String = "test-token",
    timeout: TimeInterval = 15
) -> URLSessionNetworkClient {
    URLSessionNetworkClient(
        configuration: NetworkConfiguration(
            baseURL: URL(string: "https://api.themoviedb.org/3")!,
            accessToken: token,
            timeout: timeout
        ),
        transport: transport
    )
}

private func expectError(
    _ expected: NetworkError,
    from outcome: StubTransport.Outcome,
    sourceLocation: SourceLocation = #_sourceLocation
) async {
    let client = makeClient(StubTransport(outcome))
    do {
        _ = try await client.get(Endpoint(path: "movie/550"), as: SampleResponse.self)
        Issue.record("Expected \(expected), got success", sourceLocation: sourceLocation)
    } catch {
        #expect(error == expected, sourceLocation: sourceLocation)
    }
}

// MARK: - Successful responses

struct NetworkClientSuccessTests {

    @Test func decodesSuccessfulResponse() async throws {
        let client = makeClient(StubTransport(.response(statusCode: 200, body: validJSON)))

        let result = try await client.get(Endpoint(path: "movie/550"), as: SampleResponse.self)

        #expect(result == SampleResponse(id: 550, originalTitle: "Fight Club"))
    }

    @Test(arguments: [200, 201, 299])
    func acceptsAny2xxStatus(statusCode: Int) async throws {
        let client = makeClient(StubTransport(.response(statusCode: statusCode, body: validJSON)))

        let result = try await client.get(Endpoint(path: "movie/550"), as: SampleResponse.self)

        #expect(result.id == 550)
    }

    @Test func buildsGETRequestWithPathAndQueryParameters() async throws {
        let transport = StubTransport(.response(statusCode: 200, body: validJSON))
        let client = makeClient(transport)
        let endpoint = Endpoint(
            path: "discover/movie",
            queryItems: [
                URLQueryItem(name: "with_genres", value: "28"),
                URLQueryItem(name: "page", value: "2")
            ]
        )

        _ = try await client.get(endpoint, as: SampleResponse.self)

        let request = try #require(await transport.receivedRequests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == "https://api.themoviedb.org/3/discover/movie?with_genres=28&page=2")
    }

    @Test func omitsQueryStringWhenNoParameters() throws {
        let request = try makeClient(StubTransport(.nonHTTPResponse)).makeRequest(for: Endpoint(path: "genre/movie/list"))

        #expect(request.url?.absoluteString == "https://api.themoviedb.org/3/genre/movie/list")
    }

    @Test func encodesSpecialCharactersInQueryParameters() throws {
        let items = [
            URLQueryItem(name: "query", value: "star wars & co"),
            URLQueryItem(name: "filter", value: "a=b+c")
        ]

        let request = try makeClient(StubTransport(.nonHTTPResponse))
            .makeRequest(for: Endpoint(path: "search/movie", queryItems: items))

        let url = try #require(request.url)
        let parsed = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
        #expect(parsed == items)
        #expect(!url.absoluteString.contains(" "))
    }
}

// MARK: - Authorization

struct NetworkClientAuthorizationTests {

    @Test func sendsBearerTokenAndJSONAcceptHeader() async throws {
        let transport = StubTransport(.response(statusCode: 200, body: validJSON))
        let client = makeClient(transport, token: "secret-token")

        _ = try await client.get(Endpoint(path: "movie/550"), as: SampleResponse.self)

        let request = try #require(await transport.receivedRequests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer secret-token")
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test func doesNotPutTokenInURL() throws {
        let request = try makeClient(StubTransport(.nonHTTPResponse), token: "secret-token")
            .makeRequest(for: Endpoint(path: "movie/550"))

        #expect(request.url?.absoluteString.contains("secret-token") == false)
    }

    @Test(arguments: [401, 403])
    func mapsUnauthorizedStatus(statusCode: Int) async {
        await expectError(.unauthorized, from: .response(statusCode: statusCode, body: Data()))
    }
}

// MARK: - Failed HTTP responses

struct NetworkClientHTTPFailureTests {

    @Test func mapsNotFound() async {
        await expectError(.notFound, from: .response(statusCode: 404, body: Data()))
    }

    @Test func mapsRateLimiting() async {
        await expectError(.rateLimited, from: .response(statusCode: 429, body: Data()))
    }

    @Test(arguments: [500, 502, 503, 599])
    func mapsServerErrors(statusCode: Int) async {
        await expectError(.server(statusCode: statusCode), from: .response(statusCode: statusCode, body: Data()))
    }

    @Test(arguments: [301, 400, 418])
    func mapsOtherStatusCodes(statusCode: Int) async {
        await expectError(.unexpectedStatusCode(statusCode), from: .response(statusCode: statusCode, body: validJSON))
    }

    @Test func rejectsNonHTTPResponse() async {
        await expectError(.invalidResponse, from: .nonHTTPResponse)
    }
}

// MARK: - Invalid JSON

struct NetworkClientDecodingTests {

    @Test(arguments: [
        "not json",
        "",
        #"{"id": "550", "original_title": "Fight Club"}"#,
        #"{"id": 550}"#,
        #"[{"id": 550, "original_title": "Fight Club"}]"#
    ])
    func mapsInvalidJSONToDecodingFailed(body: String) async {
        await expectError(.decodingFailed, from: .response(statusCode: 200, body: Data(body.utf8)))
    }
}

// MARK: - Connectivity and timeout

struct NetworkClientConnectivityTests {

    @Test(arguments: [
        URLError.Code.notConnectedToInternet,
        .networkConnectionLost,
        .cannotFindHost,
        .cannotConnectToHost,
        .dnsLookupFailed
    ])
    func mapsConnectivityFailures(code: URLError.Code) async {
        await expectError(.noConnection, from: .failure(URLError(code)))
    }

    @Test func mapsTimeout() async {
        await expectError(.timeout, from: .failure(URLError(.timedOut)))
    }

    @Test func appliesConfiguredTimeoutToRequest() throws {
        let request = try makeClient(StubTransport(.nonHTTPResponse), timeout: 7)
            .makeRequest(for: Endpoint(path: "movie/550"))

        #expect(request.timeoutInterval == 7)
    }

    @Test func usesDefaultTimeout() {
        let configuration = NetworkConfiguration(baseURL: URL(string: "https://example.com")!, accessToken: "t")

        #expect(configuration.timeout == NetworkConfiguration.defaultTimeout)
    }

    @Test func mapsCancellation() async {
        await expectError(.cancelled, from: .failure(URLError(.cancelled)))
        await expectError(.cancelled, from: .failure(CancellationError()))
    }

    @Test func mapsUnknownTransportError() async {
        struct SomeError: Error {}
        await expectError(.unknown, from: .failure(SomeError()))
    }
}

// MARK: - Mapping to domain errors

struct NetworkErrorMappingTests {

    @Test(arguments: [
        (NetworkError.noConnection, AppError.noConnection),
        (.timeout, .timeout),
        (.unauthorized, .unauthorized),
        (.notFound, .notFound),
        (.rateLimited, .rateLimited),
        (.server(statusCode: 503), .server),
        (.invalidResponse, .invalidData),
        (.decodingFailed, .invalidData),
        (.unexpectedStatusCode(418), .invalidData),
        (.invalidURL, .unknown),
        (.cancelled, .unknown),
        (.unknown, .unknown)
    ])
    func mapsToAppError(networkError: NetworkError, expected: AppError) {
        #expect(networkError.appError == expected)
    }
}
