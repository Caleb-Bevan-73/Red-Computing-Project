//
//  Red_ComputingApp.swift
//  Red Computing
//
//  Created by Caleb Bevan on 11/6/26.
//

// Creates the shared workspace view model and supplies it to the root interface.

import SwiftUI

@main
struct Red_ComputingApp: App {
    @State private var viewModel = MyBuildsViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}
