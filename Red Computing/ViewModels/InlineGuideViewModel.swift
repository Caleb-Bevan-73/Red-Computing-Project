// Resolves in-app glossary navigation without affecting the build workspace.
// Hold the guide destination requested by an inline educational link.
// The enclosing navigation hierarchy decides how that destination is actually shown.

import Foundation
import Observation

// Observation makes properties read by a view participate in its automatic UI updates.
@MainActor
@Observable
final class InlineGuideViewModel {
    var destination: GuideDestination?

    // Accept a recognized internal guide URL and publish its destination; invalid internal links remain
    // unhandled.
    func open(_ url: URL) -> Bool {
        guard let guide = GuideGlossary.destination(for: url) else { return false }
        // Resolve first, then publish a destination. A rejected URL leaves navigation
        // state unchanged and lets the caller report that the link was not handled.
        destination = guide
        return true
    }
}

