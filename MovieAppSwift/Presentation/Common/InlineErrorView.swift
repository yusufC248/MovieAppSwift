//
//  InlineErrorView.swift
//  MovieAppSwift
//

import SwiftUI

/// Compact error with a retry button, for a failure inside a screen that still shows content.
struct InlineErrorView: View {

    let error: AppError
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text(error.message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("Try Again", action: retry)
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

#Preview {
    InlineErrorView(error: .noConnection, retry: {})
}
