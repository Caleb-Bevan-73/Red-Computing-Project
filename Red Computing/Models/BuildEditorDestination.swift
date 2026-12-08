// Defines mutually exclusive editor destinations so competing sheets cannot open together.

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

    mutating func returnToEditor() { destinations.removeAll() }
}
