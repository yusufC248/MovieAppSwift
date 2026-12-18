//
//  NetworkError.swift
//  MovieAppSwift
//

import Foundation

nonisolated enum NetworkError: Error, Equatable, Sendable {
    case invalidURL
    case noConnection
    case timeout
    case cancelled
    case unauthorized
    case notFound
    case rateLimited
    case server(statusCode: Int)
    case unexpectedStatusCode(Int)
    case invalidResponse
    case decodingFailed
    case unknown

    init(statusCode: Int) {
        switch statusCode {
        case 401, 403: self = .unauthorized
        case 404: self = .notFound
        case 429: self = .rateLimited
        case 500...599: self = .server(statusCode: statusCode)
        default: self = .unexpectedStatusCode(statusCode)
        }
    }

    init(urlError: URLError) {
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .cannotFindHost,
             .cannotConnectToHost, .dnsLookupFailed, .dataNotAllowed,
             .internationalRoamingOff, .callIsActive:
            self = .noConnection
        case .timedOut:
            self = .timeout
        case .cancelled:
            self = .cancelled
        case .badServerResponse, .cannotParseResponse, .zeroByteResource:
            self = .invalidResponse
        default:
            self = .unknown
        }
    }

    /// The domain error shown to upper layers.
    var appError: AppError {
        switch self {
        case .noConnection: .noConnection
        case .timeout: .timeout
        case .unauthorized: .unauthorized
        case .notFound: .notFound
        case .rateLimited: .rateLimited
        case .server: .server
        case .invalidResponse, .decodingFailed, .unexpectedStatusCode: .invalidData
        case .invalidURL, .cancelled, .unknown: .unknown
        }
    }
}
