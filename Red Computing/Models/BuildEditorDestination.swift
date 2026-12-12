// Defines mutually exclusive editor destinations so competing sheets cannot open together.
// Represent destinations within the build editor without storing view instances.
// Clearing the editor path returns to its root while the workspace keeps its current data.

/// Presentation destinations that can cover the editor when guidance is requested.
/// Clearing these routes changes navigation only, never component or saved-build data.
nonisolated enum BuildEditorDestination: Hashable {
    case component(PartKind)
    case compatibilityGuide
    case purchaseChecklist
}

/// Native bindings need a writable, stable accessor without a dictionary default autoclosure.
nonisolated struct BuildEditorNavigation {
    private var destinations: Set<BuildEditorDestination> = []

    subscript(presenting route: BuildEditorDestination) -> Bool {
        get { destinations.contains(route) }
        set {
            // A focused native destination must finish before another request.
            // Repeated requests are idempotent; conflicting requests are not queued.
            if newValue, destinations.isEmpty || destinations.contains(route) { destinations.insert(route) }
            else { destinations.remove(route) }
        }
    }

    // Clear pushed editor destinations; the caller's existing workspace remains the source of build data.
    mutating func returnToEditor() { destinations.removeAll() }
}
