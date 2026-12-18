//
//  PaginationFooter.swift
//  MovieAppSwift
//

import SwiftUI

/// Last row of an infinite list: a spinner while more pages remain, or an error with retry.
/// The spinner also asks for the next page when it scrolls into view.
struct PaginationFooter: View {

    let state: PaginationState
    let hasMorePages: Bool
    let loadNextPage: () async -> Void

    var body: some View {
        switch state {
        case .failed(let error):
            InlineErrorView(error: error) {
                Task { await loadNextPage() }
            }
            .listRowSeparator(.hidden)

        case .idle, .loading:
            if hasMorePages {
                ProgressView()
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .listRowSeparator(.hidden)
                    .onAppear { Task { await loadNextPage() } }
            }
        }
    }
}
