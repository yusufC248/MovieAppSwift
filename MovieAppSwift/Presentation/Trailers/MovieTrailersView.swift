//
//  MovieTrailersView.swift
//  MovieAppSwift
//

import SwiftUI

struct MovieTrailersView: View {

    @State private var viewModel: MovieTrailersViewModel
    private let movieTitle: String

    init(movieTitle: String, viewModel: MovieTrailersViewModel) {
        self.movieTitle = movieTitle
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .navigationTitle("Trailers")
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.loadIfNeeded() }
            .videoUnavailableAlert(viewModel)
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading trailers…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded(let videos):
            List {
                Section {
                    ForEach(videos) { video in
                        Button {
                            Task { await viewModel.select(video) }
                        } label: {
                            VideoRow(video: video)
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens on YouTube")
                    }
                } header: {
                    if !movieTitle.isEmpty {
                        Text(movieTitle)
                    }
                }
            }
            .listStyle(.plain)

        case .empty:
            ContentUnavailableView {
                Label("No Trailers", systemImage: "play.slash")
            } description: {
                Text("No YouTube trailers are available for this movie.")
            } actions: {
                Button("Try Again") { Task { await viewModel.load() } }
            }

        case .failed(let error):
            ErrorStateView(error: error) {
                Task { await viewModel.load() }
            }
        }
    }
}

/// One video: thumbnail, name, type, official badge and date. Shared with the details screen.
struct VideoRow: View {

    let video: MovieVideo

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(video.displayName)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if !video.type.isEmpty {
                        Text(video.type)
                    }
                    if video.isOfficial {
                        Text("Official")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.tint.opacity(0.15), in: .capsule)
                            .foregroundStyle(.tint)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
                if let publishedAt = video.publishedAt {
                    Text(publishedAt.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right.square")
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var thumbnail: some View {
        RemoteImage(url: video.youTubeThumbnailURL, placeholderSymbol: "play.rectangle")
            .frame(width: 120, height: 68)
            .overlay {
                Image(systemName: "play.circle.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .shadow(radius: 2)
            }
            .clipShape(.rect(cornerRadius: 6))
            .accessibilityHidden(true)
    }
}

private extension MovieVideo {
    var displayName: String { name.isEmpty ? "Untitled video" : name }
}

extension View {

    /// Shows an alert while the view model holds a video that could not be opened.
    func videoUnavailableAlert(_ viewModel: MovieTrailersViewModel) -> some View {
        alert(
            "Video Unavailable",
            isPresented: Binding(
                get: { viewModel.unavailableVideo != nil },
                set: { if !$0 { viewModel.unavailableVideo = nil } }
            ),
            presenting: viewModel.unavailableVideo
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { video in
            Text("\"\(video.displayName)\" can't be opened on YouTube right now.")
        }
    }
}

#if DEBUG
private struct PreviewVideoRepository: VideoRepository {
    let result: Result<[MovieVideo], AppError>

    func fetchMovieVideos(movieID: Int) async throws(AppError) -> [MovieVideo] {
        try result.get()
    }
}

private func previewTrailers(_ result: Result<[MovieVideo], AppError>) -> some View {
    NavigationStack {
        MovieTrailersView(
            movieTitle: "Fight Club",
            viewModel: MovieTrailersViewModel(
                movieID: 550,
                getMovieVideos: GetMovieVideosUseCase(repository: PreviewVideoRepository(result: result)),
                openURL: { _ in false }
            )
        )
    }
}

#Preview("Loaded") {
    previewTrailers(.success([
        MovieVideo(id: "1", name: "Official Trailer", key: "BdJKm16Co6M", site: "YouTube",
                   type: "Trailer", isOfficial: true, publishedAt: .now),
        MovieVideo(id: "2", name: "Teaser", key: "SUXWAEX2jlg", site: "YouTube",
                   type: "Teaser", isOfficial: false, publishedAt: nil)
    ]))
}

#Preview("No trailers") {
    previewTrailers(.success([]))
}

#Preview("Error") {
    previewTrailers(.failure(.noConnection))
}
#endif
