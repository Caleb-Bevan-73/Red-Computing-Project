//
// Create the shared build editor model at the app's composition root.
// The window receives that model so child screens work with the same workspace state.
//  Red_ComputingApp.swift
//  Red Computing
//
//  Created by Caleb Bevan on 11/6/26.
//

// Creates the shared workspace view model and supplies it to the root interface.

import SwiftUI

@main
struct Red_ComputingApp: App {
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = MyBuildsViewModel()

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}
