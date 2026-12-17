//
//  AppRouter.swift
//  MovieAppSwift
//

import Observation

/// Owns the navigation path. ViewModels and views ask the router to navigate
/// instead of holding navigation state themselves.
@Observable
final class AppRouter {

    var path: [AppRoute] = []

    func push(_ route: AppRoute) {
        path.append(route)
    }

    func pop() {
        guard !path.isEmpty else { return }
        path.removeLast()
    }

    func popToRoot() {
        path.removeAll()
    }
}
