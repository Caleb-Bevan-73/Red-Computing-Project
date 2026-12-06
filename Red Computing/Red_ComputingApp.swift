//
//  Red_ComputingApp.swift
//  Red Computing
//
//  Created by Caleb Bevan on 11/6/26.
//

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
