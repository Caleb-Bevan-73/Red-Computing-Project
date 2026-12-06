/// Presentation destinations that can cover the editor when guidance is requested.
/// Clearing these routes changes navigation only, never component or saved-build data.
nonisolated enum BuildEditorDestination: Hashable {
    case component(PartKind)
    case compatibilityGuide
    case purchaseChecklist
    case comparison
}

/// Native bindings need a writable, stable accessor without a dictionary default autoclosure.
nonisolated struct BuildEditorNavigation {
    private var destinations: Set<BuildEditorDestination> = []

    subscript(presenting route: BuildEditorDestination) -> Bool {
        get { destinations.contains(route) }
        set {
            if newValue { destinations.insert(route) }
            else { destinations.remove(route) }
        }
    }

    mutating func returnToEditor() { destinations.removeAll() }
}
