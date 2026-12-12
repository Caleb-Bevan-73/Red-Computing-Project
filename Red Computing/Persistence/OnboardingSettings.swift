// Persists introduction preferences separately from saved builds and workspace recovery.
// Persist introduction and guided-build progress separately from build configurations.
// The protocol lets tests supply progress storage without changing the app's presentation logic.

import Foundation

@MainActor
protocol OnboardingProgressStoring {
    func load() -> OnboardingProgress
    func save(_ progress: OnboardingProgress) throws
}

/// Small nonsensitive preferences, completely separate from build records.
@MainActor
final class OnboardingSettings: OnboardingProgressStoring {
    private let defaults: UserDefaults
    private let key = "onboarding.progress.v1"

    init(defaults: UserDefaults) { self.defaults = defaults }

    // Choose ordinary progress storage or the existing isolated test namespace at the composition boundary.
    static func live() -> OnboardingSettings {
        #if DEBUG
        let env = ProcessInfo.processInfo.environment
        if let namespace = env["RED_COMPUTING_TEST_WORKSPACE"], UUID(uuidString: namespace) != nil,
           let defaults = UserDefaults(suiteName: "RedComputing-Onboarding-" + namespace) {
            // Existing functional tests get an explicit deterministic disposition.
            // Onboarding tests opt into the real first-use path with their own UUID.
            if env["RED_COMPUTING_TEST_ONBOARDING"] != "enabled", defaults.data(forKey: "onboarding.progress.v1") == nil {
                let settings = OnboardingSettings(defaults: defaults)
                try? settings.save(OnboardingProgress(introduction: .skipped))
                return settings
            }
            return OnboardingSettings(defaults: defaults)
        }
        #endif
        return OnboardingSettings(defaults: .standard)
    }

    /// Deterministic accessibility environment injection, only in an isolated debug UI fixture.
    static var reducedMotionFixture: Bool {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        return UUID(uuidString: environment["RED_COMPUTING_TEST_WORKSPACE"] ?? "") != nil
            && environment["RED_COMPUTING_TEST_REDUCE_MOTION"] == "enabled"
        #else
        return false
        #endif
    }

    // Decode saved progress or return the documented initial state; loading does not advance a lesson.
    func load() -> OnboardingProgress {
        guard let data = defaults.data(forKey: key) else { return OnboardingProgress() }
        // Unknown/corrupt settings must not trigger unexpected branding over existing work.
        return (try? JSONDecoder().decode(OnboardingProgress.self, from: data))
            ?? OnboardingProgress(introduction: .returning)
    }

    // Encode the requested progress and report failure rather than claiming an unsuccessful write was kept.
    func save(_ progress: OnboardingProgress) throws {
        // Encode before replacing the preference. If encoding throws, the existing
        // progress value remains available; this operation never writes workspace files.
        defaults.set(try JSONEncoder().encode(progress), forKey: key)
    }
}
