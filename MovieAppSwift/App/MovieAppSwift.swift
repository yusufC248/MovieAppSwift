//
//  MovieAppSwift.swift
//  MovieAppSwift
//
//  Created by Yusuf on 09/12/26.
//

import SwiftUI

@main
struct MovieAppSwift: App {

    @State private var compositionRoot = CompositionRoot()

    var body: some Scene {
        WindowGroup {
            compositionRoot.makeRootView()
        }
    }
}
