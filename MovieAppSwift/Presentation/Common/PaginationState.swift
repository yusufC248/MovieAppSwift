//
//  PaginationState.swift
//  MovieAppSwift
//

/// State of loading the pages after the first one in an infinite list.
enum PaginationState: Equatable {
    case idle
    case loading
    case failed(AppError)
}
