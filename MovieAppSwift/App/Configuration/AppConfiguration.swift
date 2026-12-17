//
//  AppConfiguration.swift
//  MovieAppSwift
//

import Foundation

/// Runtime configuration read from the app's Info.plist.
///
/// Values are injected at build time: `.env` -> `*.xcconfig` -> `INFOPLIST_KEY_*` -> Info.plist.
/// No credential is stored in source code.
nonisolated struct AppConfiguration: Equatable, Sendable {

    enum Environment: String, Sendable {
        case development
        case production
    }

    enum Key {
        static let environment = "APP_ENVIRONMENT"
        static let apiBaseURL = "TMDB_BASE_URL"
        static let apiAccessToken = "TMDB_ACCESS_TOKEN"
    }

    let environment: Environment
    let apiBaseURL: URL
    let apiAccessToken: String

    init(environment: Environment, apiBaseURL: URL, apiAccessToken: String) {
        self.environment = environment
        self.apiBaseURL = apiBaseURL
        self.apiAccessToken = apiAccessToken
    }

    init(infoDictionary: [String: Any]) throws(ConfigurationError) {
        let environmentValue = try Self.value(for: Key.environment, in: infoDictionary)
        guard let environment = Environment(rawValue: environmentValue) else {
            throw .invalidValue(key: Key.environment)
        }

        let baseURLValue = try Self.value(for: Key.apiBaseURL, in: infoDictionary)
        guard let apiBaseURL = URL(string: baseURLValue),
              apiBaseURL.scheme == "https",
              apiBaseURL.host() != nil else {
            throw .invalidValue(key: Key.apiBaseURL)
        }

        let apiAccessToken = try Self.value(for: Key.apiAccessToken, in: infoDictionary)

        self.init(environment: environment, apiBaseURL: apiBaseURL, apiAccessToken: apiAccessToken)
    }

    static func load(from bundle: Bundle = .main) throws(ConfigurationError) -> AppConfiguration {
        try AppConfiguration(infoDictionary: bundle.infoDictionary ?? [:])
    }

    /// Returns a non-empty, resolved value. An unset build setting resolves to an empty
    /// string; an unexpanded one stays as `$(NAME)`. Both count as missing.
    private static func value(for key: String, in infoDictionary: [String: Any]) throws(ConfigurationError) -> String {
        let value = (infoDictionary[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !value.isEmpty, !value.hasPrefix("$(") else {
            throw .missingValue(key: key)
        }
        return value
    }
}

nonisolated enum ConfigurationError: Error, Equatable, Sendable {
    case missingValue(key: String)
    case invalidValue(key: String)
}
