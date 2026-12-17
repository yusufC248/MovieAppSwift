//
//  AppError.swift
//  MovieAppSwift
//

import Foundation

/// Common error type shared across layers.
///
/// The Data layer maps its own failures into `AppError`; the Presentation layer
/// shows `message` to the user. No layer exposes raw infrastructure errors upward.
nonisolated enum AppError: Error, Equatable, Sendable {
    case configuration
    case noConnection
    case timeout
    case unauthorized
    case notFound
    case rateLimited
    case server
    case invalidData
    case unknown

    var message: String {
        switch self {
        case .configuration:
            "The app is not configured correctly. Check the API settings."
        case .noConnection:
            "No internet connection. Check your connection and try again."
        case .timeout:
            "The request took too long. Please try again."
        case .unauthorized:
            "Access was denied. Check the API credentials."
        case .notFound:
            "The requested content could not be found."
        case .rateLimited:
            "Too many requests. Please wait a moment and try again."
        case .server:
            "The server is having trouble. Please try again later."
        case .invalidData:
            "Received unexpected data. Please try again later."
        case .unknown:
            "Something went wrong. Please try again."
        }
    }

    init(_ error: any Error) {
        self = (error as? AppError) ?? .unknown
    }
}
