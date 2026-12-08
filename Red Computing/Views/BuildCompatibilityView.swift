// Displays the workspace's compatibility findings and their associated learning resources.

import SwiftUI

struct BuildCompatibilityView: View {
    let checks: [CompatibilityCheck]
    let sectionFocus: AccessibilityFocusState<BuildSection?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            BuildSectionHeading(section: .compatibility, focus: sectionFocus)
            Text("Checks cover documented parts and installation assumptions. Unknown does not mean compatible.")
                .font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            ForEach(checks) { check in
                CompatibilityCheckView(check: check)
            }
        }
        .workshopCard()
    }
}
