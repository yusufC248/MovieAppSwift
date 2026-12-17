//
//  CompositionRoot.swift
//  MovieAppSwift
//
//  Created by Yusuf on 09/12/26.
//

import Foundation
import OSLog

/// Builds and owns the app's object graph. All dependencies are created here
/// and passed down through initializers (manual constructor injection).
@MainActor
final class CompositionRoot {

    let router: AppRouter
    let configuration: AppConfiguration?
    let startupError: AppError?

    private static let logger = Logger(subsystem: "com.yusuf.movieappswift", category: "Configuration")

    init(bundle: Bundle = .main) {
        router = AppRouter()

        do {
            configuration = try AppConfiguration.load(from: bundle)
            startupError = nil
        } catch {
            // Logs only the key name, never a value.
            Self.logger.error("Configuration failed: \(String(describing: error), privacy: .public)")
            configuration = nil
            startupError = .configuration
        }
    }

    func makeRootView() -> RootView {
        RootView(router: router, startupError: startupError)
    }
}
