// Provides consistent editor section headings and controls for jumping between sections.

import SwiftUI

struct BuildSectionHeading: View {
    let section: BuildSection
    let focus: AccessibilityFocusState<BuildSection?>.Binding

    var body: some View {
        Label(section.title, systemImage: section.symbol)
            .font(.title2.bold())
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            .accessibilityFocused(focus, equals: section)
            .accessibilityIdentifier(section == .components ? "coreComponentsHeading" : "buildSection-" + section.rawValue)
            // Use the same typed section identity for scrolling and accessibility focus.
            // Display-label changes should not break Jump to Section targets.
            .id(section)
    }
}

struct BuildSectionJumpMenu: View {
    let jump: (BuildSection) -> Void

    var body: some View {
        Menu {
            ForEach(BuildSection.allCases) { section in
                Button(section.title, systemImage: section.symbol) { jump(section) }
            }
        } label: {
            Label("Jump to Section", systemImage: "list.bullet")
                .font(.subheadline.bold())
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityHint("Moves to a section in My Builds.")
        .accessibilityIdentifier("buildSectionJump")
        .padding(.horizontal, 24)
        .background(WorkshopTheme.cardBackground)
    }
}
