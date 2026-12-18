//
//  AppRouter.swift
//  MovieAppSwift
//

import Observation

/// Owns the navigation path. ViewModels and views ask the router to navigate
/// instead of holding navigation state themselves. Going back is handled by the
/// navigation stack, which removes routes from `path` through its binding.
@Observable
final class AppRouter {

    var path: [AppRoute] = []

    /// Pushes a screen. Ignores a route that is already on top, so a double tap
    /// does not stack the same screen twice.
    func push(_ route: AppRoute) {
        guard path.last != route else { return }
        path.append(route)
    }
}
