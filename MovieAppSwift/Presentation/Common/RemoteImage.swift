//
//  RemoteImage.swift
//  MovieAppSwift
//

import SwiftUI

/// Loads an image from the network. Shows a spinner while loading and a neutral
/// placeholder when the URL is missing or the image fails to load.
/// The caller sets the frame; the image fills it.
struct RemoteImage: View {

    let url: URL?
    var placeholderSymbol = "photo"

    var body: some View {
        AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.2))) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            case .empty where url != nil:
                placeholder { ProgressView() }
            default:
                placeholder {
                    Image(systemName: placeholderSymbol)
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func placeholder(@ViewBuilder _ content: () -> some View) -> some View {
        ZStack {
            Rectangle().fill(.quaternary)
            content()
        }
    }
}

#Preview("Missing URL") {
    RemoteImage(url: nil, placeholderSymbol: "film")
        .frame(width: 100, height: 150)
}
