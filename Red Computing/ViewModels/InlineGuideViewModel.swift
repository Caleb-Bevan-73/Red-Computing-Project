// Resolves in-app glossary navigation without affecting the build workspace.

import Foundation
import Observation

@MainActor
@Observable
final class InlineGuideViewModel {
    var destination: GuideDestination?

    func open(_ url: URL) -> Bool {
        guard let guide = GuideGlossary.destination(for: url) else { return false }
        // Resolve first, then publish a destination. A rejected URL leaves navigation
        // state unchanged and lets the caller report that the link was not handled.
        destination = guide
        return true
    }
}

