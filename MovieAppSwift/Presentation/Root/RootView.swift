//
//  RootView.swift
//  MovieAppSwift
//

import SwiftUI

/// Hosts the app's single navigation stack. `root` is the first screen;
/// every other screen is pushed through `AppRouter` and built by `destination`.
struct RootView<Root: View, Destination: View>: View {

    @Bindable var router: AppRouter
    let root: Root
    @ViewBuilder let destination: (AppRoute) -> Destination

    var body: some View {
        NavigationStack(path: $router.path) {
            root
                .navigationDestination(for: AppRoute.self) { route in
                    destination(route)
                }
        }
    }
}

#Preview {
    RootView(router: AppRouter(), root: Text("Root")) { _ in
        Text("Destination")
    }
}
