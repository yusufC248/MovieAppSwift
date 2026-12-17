//
//  RootView.swift
//  MovieAppSwift
//

import SwiftUI

/// Hosts the app's single navigation stack.
struct RootView: View {

    @Bindable var router: AppRouter
    let startupError: AppError?

    var body: some View {
        if let startupError {
            ErrorStateView(error: startupError)
        } else {
            NavigationStack(path: $router.path) {
                // Replaced by the genre list in Phase 3.
                ContentUnavailableView(
                    "Movie Catalogue",
                    systemImage: "film",
                    description: Text("Movie genres will appear here.")
                )
                .navigationTitle("Genres")
                .navigationDestination(for: AppRoute.self) { route in
                    destination(for: route)
                }
            }
        }
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        // Each case gets its real screen in a later phase.
        switch route {
        case .movies(_, let genreName):
            ContentUnavailableView(genreName, systemImage: "film.stack")
        case .movieDetails:
            ContentUnavailableView("Movie Details", systemImage: "film")
        }
    }
}

#Preview {
    RootView(router: AppRouter(), startupError: nil)
}

#Preview("Configuration error") {
    RootView(router: AppRouter(), startupError: .configuration)
}
