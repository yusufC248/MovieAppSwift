//
//  ErrorStateView.swift
//  MovieAppSwift
//

import SwiftUI

/// Shared full-screen error state with an optional retry action.
struct ErrorStateView: View {

    let error: AppError
    var retry: (() -> Void)?

    var body: some View {
        ContentUnavailableView {
            Label("Something Went Wrong", systemImage: "exclamationmark.triangle")
        } description: {
            Text(error.message)
        } actions: {
            if let retry {
                Button("Try Again", action: retry)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

#Preview("With retry") {
    ErrorStateView(error: .noConnection, retry: {})
}

#Preview("Without retry") {
    ErrorStateView(error: .configuration)
}
