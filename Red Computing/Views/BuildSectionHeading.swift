// Provides consistent editor section headings and controls for jumping between sections.
// Give build sections readable headings and stable navigation targets.
// The jump menu forwards a section choice to its caller rather than changing build data.

import SwiftUI

struct BuildSectionHeading: View {
    let section: BuildSection
    let focus: AccessibilityFocusState<BuildSection?>.Binding

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Supply readable text and a symbol together; the surrounding label style controls their
        // presentation.
        Label(section.title, systemImage: section.symbol)
            .font(.title2.bold())
            // Preserve the full vertical text measurement while still allowing horizontal wrapping.
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
            // Bind assistive-technology focus to presentation state rather than changing the underlying
            // data.
            .accessibilityFocused(focus, equals: section)
            // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
            .accessibilityIdentifier(section == .components ? "coreComponentsHeading" : "buildSection-" + section.rawValue)
            // Use the same typed section identity for scrolling and accessibility focus.
            // Display-label changes should not break Jump to Section targets.
            .id(section)
    }
}

struct BuildSectionJumpMenu: View {
    let jump: (BuildSection) -> Void

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        Menu {
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(BuildSection.allCases) { section in
                // Keep the activation closure separate from the label: constructing the view does not run
                // the action.
                Button(section.title, systemImage: section.symbol) { jump(section) }
            }
        } label: {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label("Jump to Section", systemImage: "list.bullet")
                .font(.subheadline.bold())
                // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                .fixedSize(horizontal: false, vertical: true)
                // Apply the declared size and alignment constraints at this point in the view’s modifier
                // chain.
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .accessibilityHint("Moves to a section in My Builds.")
        // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
        .accessibilityIdentifier("buildSectionJump")
        // Inset this view at this point in the modifier chain; modifier order affects the resulting layout.
        .padding(.horizontal, 24)
        .background(WorkshopTheme.cardBackground)
    }
}
