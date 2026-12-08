// Coordinates tab and editor navigation, including guarded requests to reveal comparison content.

import Observation

/// In-session presentation coordination only. Storage and replacement guards stay
/// with MyBuildsViewModel; comparison controls stay with ComparisonViewModel.
@MainActor
@Observable
final class WorkspaceNavigationViewModel {
    var selectedTab: WorkspaceTab = .builds
    var editor = BuildEditorNavigation()
    // Compare needs an explicit path because its cross-tab shortcut reveals the
    // comparison surface. Other stacks keep their existing native local history.
    var comparisonPath: [GuideDestination] = []
    private(set) var comparisonSurfaceRequest = 0

    /// Reject while a task is presented. Nothing is queued to surprise the user
    /// after cancellation; callers can request again after finishing that task.
    @discardableResult
    func openCompare(presentationActive: Bool) -> Bool {
        guard !presentationActive else { return false }
        comparisonPath.removeAll()
        // A tab already selected would not signal a new reveal request. Incrementing
        // this value also lets the existing Compare view respond to a repeated shortcut.
        comparisonSurfaceRequest += 1
        selectedTab = .compare
        return true
    }

    func revealEditor() {
        // Clear covering editor destinations before selecting its tab. The editor's
        // workspace and unsaved-change checks are retained by their existing owner.
        editor.returnToEditor()
        selectedTab = .builds
    }
}
