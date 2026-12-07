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
        comparisonSurfaceRequest += 1
        selectedTab = .compare
        return true
    }

    func revealEditor() {
        editor.returnToEditor()
        selectedTab = .builds
    }
}
