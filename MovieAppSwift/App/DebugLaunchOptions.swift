//
//  DebugLaunchOptions.swift
//  MovieAppSwift
//
//  Debug-only launch arguments that open the app on a given screen, used to take
//  README screenshots with `xcrun simctl launch`. Compiled out of Release builds.
//
//  -DebugStartRoutes "movies:28:Action|movieDetails:550"
//      Pushes these routes on launch, in order. Forms:
//      movies:<genreID>:<name>, movieDetails:<movieID>,
//      movieReviews:<movieID>:<title>, movieTrailers:<movieID>:<title>
//  -DebugSearchText "matrix"
//      Starts the home screen with this text in the search field.
//

#if DEBUG
import Foundation

enum DebugLaunchOptions {

    static var startRoutes: [AppRoute] {
        guard let value = UserDefaults.standard.string(forKey: "DebugStartRoutes") else { return [] }
        return value.split(separator: "|").compactMap { route(from: String($0)) }
    }

    static var searchText: String {
        UserDefaults.standard.string(forKey: "DebugSearchText") ?? ""
    }

    static func route(from text: String) -> AppRoute? {
        let parts = text.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count >= 2, let id = Int(parts[1]) else { return nil }
        let name = parts.count == 3 ? parts[2] : ""
        switch parts[0] {
        case "movies": return .movies(genreID: id, genreName: name)
        case "movieDetails": return .movieDetails(movieID: id)
        case "movieReviews": return .movieReviews(movieID: id, movieTitle: name)
        case "movieTrailers": return .movieTrailers(movieID: id, movieTitle: name)
        default: return nil
        }
    }
}
#endif
