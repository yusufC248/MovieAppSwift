//
//  MovieReviewsView.swift
//  MovieAppSwift
//

import SwiftUI

struct MovieReviewsView: View {

    @State private var viewModel: MovieReviewsViewModel
    private let movieTitle: String

    init(movieTitle: String, viewModel: MovieReviewsViewModel) {
        self.movieTitle = movieTitle
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        content
            .navigationTitle("Reviews")
            .navigationBarTitleDisplayMode(.inline)
            .task { await viewModel.loadIfNeeded() }
    }

    @ViewBuilder
    private var content: some View {
        switch viewModel.state {
        case .idle, .loading:
            ProgressView("Loading reviews…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)

        case .loaded:
            List {
                Section {
                    ForEach(viewModel.reviews) { review in
                        ReviewRow(review: review)
                            .onAppear {
                                Task { await viewModel.loadMoreIfNeeded(currentReview: review) }
                            }
                    }
                    PaginationFooter(
                    state: viewModel.paginationState,
                    hasMorePages: viewModel.hasMorePages,
                    loadNextPage: viewModel.loadNextPage
                )
                } header: {
                    if !movieTitle.isEmpty {
                        Text(movieTitle)
                    }
                }
            }
            .listStyle(.plain)

        case .empty:
            ContentUnavailableView {
                Label("No Reviews Yet", systemImage: "text.bubble")
            } description: {
                Text("No one has reviewed this movie yet.")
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

/// One review: author, date, rating and text. Shared with the details screen.
struct ReviewRow: View {

    let review: Review
    /// When `false`, long text stays cut at the collapsed limit with no Show More button.
    var isExpandable = true
    @State private var isExpanded = false

    /// Long reviews start collapsed to this many lines.
    private static let collapsedLineLimit = 6
    /// Shorter reviews fit in the collapsed lines, so they get no Show More button.
    private static let collapsibleLength = 300

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(review.author.isEmpty ? "Anonymous" : review.author)
                        .font(.headline)
                    Text(review.createdAt?.formatted(date: .abbreviated, time: .omitted) ?? "Date unknown")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                rating
            }

            if let content = review.content {
                Text(content)
                    .font(.body)
                    .lineLimit(isExpanded ? nil : Self.collapsedLineLimit)
                    .fixedSize(horizontal: false, vertical: true)
                if isExpandable && content.count > Self.collapsibleLength {
                    Button(isExpanded ? "Show Less" : "Show More") {
                        withAnimation { isExpanded.toggle() }
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                }
            } else {
                Text("This review has no text.")
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    @ViewBuilder
    private var rating: some View {
        if let rating = review.rating {
            let value = rating.formatted(.number.precision(.fractionLength(0...1)))
            HStack(spacing: 4) {
                Image(systemName: "star.fill").foregroundStyle(.yellow)
                Text(value)
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Rated \(value) out of 10")
        } else {
            Text("No rating")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}

#if DEBUG
private struct PreviewReviewRepository: ReviewRepository {
    let result: Result<[Review], AppError>

    func fetchMovieReviews(movieID: Int, page: Int) async throws(AppError) -> ReviewPage {
        let reviews = try result.get().map { review in
            Review(id: "\(page)-\(review.id)", author: review.author, content: review.content,
                   rating: review.rating, createdAt: review.createdAt)
        }
        return ReviewPage(reviews: reviews, page: page, totalPages: 3)
    }
}

private func previewReviews(_ result: Result<[Review], AppError>) -> some View {
    NavigationStack {
        MovieReviewsView(
            movieTitle: "Fight Club",
            viewModel: MovieReviewsViewModel(
                movieID: 550,
                getMovieReviews: GetMovieReviewsUseCase(repository: PreviewReviewRepository(result: result))
            )
        )
    }
}

#Preview("Loaded") {
    previewReviews(.success([
        Review(id: "a", author: "Goddard", content: String(repeating: "Pretty awesome movie. ", count: 40),
               rating: 9, createdAt: .now),
        Review(id: "b", author: "", content: nil, rating: nil, createdAt: nil),
        Review(id: "c", author: "Brett Pascoe", content: "Fun, if a little long.", rating: 6.5, createdAt: .now)
    ]))
}

#Preview("Empty") {
    previewReviews(.success([]))
}

#Preview("Error") {
    previewReviews(.failure(.noConnection))
}
#endif
