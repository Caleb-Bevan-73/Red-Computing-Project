// Composes the complete offline policy inside the caller's existing navigation stack.
// Compose the complete policy reader inside Learn's existing navigation stack.
// Use semantic native text and system links; decoding and presentation state remain outside layout code.

import SwiftUI

struct PrivacyPolicyView: View {
    // Retain this observable presentation model across SwiftUI body evaluations.
    @State private var viewModel = PrivacyPolicyViewModel()
    // System text-size preference used to choose an accessible layout.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Let content scroll through the available viewport instead of assuming it fits on one screen.
        ScrollView {
            // Arrange these child views vertically; the declared alignment and spacing control their shared
            // layout.
            VStack(alignment: .leading, spacing: 24) {
                switch viewModel.state {
                case .loading:
                    // Show an explicit in-progress state while the associated work is not yet ready to
                    // read.
                    ProgressView("Loading Privacy Policy")
                case let .available(policy, sections):
                    PrivacyPolicyContentView(policy: policy, sections: sections, websiteURL: viewModel.websiteURL)
                // Keep resource failure visible and retain the website fallback; a missing approved bundle
                // is a release verification failure.
                case .unavailable:
                    // Explain the unavailable or empty state explicitly instead of leaving a silently blank
                    // content area.
                    ContentUnavailableView("Privacy Policy Unavailable", systemImage: "doc.text",
                                           description: Text("The bundled policy could not be read. You can open the privacy policy on the website."))
                        // Expose a stable automation identifier; this is separate from the user-facing
                        // VoiceOver label.
                        .accessibilityIdentifier("privacyPolicyUnavailable")
                    if let url = viewModel.websiteURL { PrivacyPolicyWebsiteLink(url: url) }
                }
            }
            // Inset this view at this point in the modifier chain; modifier order affects the resulting
            // layout.
            .padding(.vertical, 24)
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 24)
            // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("privacyPolicyScroll")
        // Match Learn’s reading viewport spacing so prose stays outside translucent system bars.
        .padding(.vertical, 16)
        // Set the title exposed by the surrounding navigation container.
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
        // Defer the small local read until the reader appears, outside repeated view initialization.
        .task { viewModel.loadIfNeeded() }
    }
}

private struct PrivacyPolicyContentView: View {
    let policy: PrivacyPolicy
    // Ordered sections supplied by the content or presentation model.
    let sections: [PrivacyPolicyViewModel.ReadingSection]
    // Public website destination kept available independently of successfully decoded reading content.
    let websiteURL: URL?

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                // Render the supplied string exactly as content rather than interpreting it as a
                // localization key.
                Text(verbatim: policy.title)
                    .font(.title.bold())
                    // Mark this text as a heading so assistive technologies can navigate the reading
                    // structure.
                    .accessibilityHeading(.h1)
                    // Expose a stable automation identifier; this is separate from the user-facing
                    // VoiceOver label.
                    .accessibilityIdentifier("privacyPolicyTitle")
                // Add only the presentation label; the approved date value itself is displayed verbatim
                // from the resource.
                Text(verbatim: "Effective date: " + policy.effectiveDate)
                    .accessibilityIdentifier("privacyPolicyEffectiveDate")
                Text(verbatim: "Publisher: " + policy.publisher)
                Text("Privacy contact:")
                if let url = policy.contactURL {
                    // Delegate activation of this destination to the URL-opening environment; showing the
                    // link alone does not fetch it.
                    Link(destination: url) { Text(verbatim: policy.email) }
                        // Apply the chosen control appearance while the enclosing button or link retains
                        // its action.
                        .buttonStyle(WorkshopButtonStyle())
                        // Supply an explicit human-readable name for assistive technologies.
                        .accessibilityLabel(Text(verbatim: "Email privacy contact: " + policy.email))
                        .accessibilityIdentifier("privacyPolicyContactLink")
                }
            }
            if let url = websiteURL { PrivacyPolicyWebsiteLink(url: url) }
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(sections) { section in
                PrivacyPolicySectionView(section: section)
            }
        }
        .font(.body)
        .multilineTextAlignment(.leading)
        // Approved English is displayed verbatim, without glossary substitution or legal translation.
    }
}

private struct PrivacyPolicySectionView: View {
    let section: PrivacyPolicyViewModel.ReadingSection

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // Arrange these child views vertically; the declared alignment and spacing control their shared
        // layout.
        VStack(alignment: .leading, spacing: 16) {
            // Render the supplied string exactly as content rather than interpreting it as a localization
            // key.
            Text(verbatim: section.id)
                .font(.title2.bold())
                // Mark this text as a heading so assistive technologies can navigate the reading structure.
                .accessibilityHeading(.h2)
            // Build repeated child views from these values; the supplied identity lets SwiftUI associate
            // each child with its data.
            ForEach(section.paragraphs) { paragraph in
                Text(verbatim: paragraph.text)
                    // Preserve the full vertical text measurement while still allowing horizontal wrapping.
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // Apply the declared size and alignment constraints at this point in the view’s modifier chain.
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PrivacyPolicyWebsiteLink: View {
    let url: URL

    // Describe the interface for the current state; this property is not a one-time drawing command.
    // SwiftUI reevaluates it when the dependencies read here change.
    var body: some View {
        // The website opens only on request; the native policy never depends on its availability.
        Link(destination: url) {
            // Supply readable text and a symbol together; the surrounding label style controls their
            // presentation.
            Label("Open Privacy Policy on Website", systemImage: "arrow.up.right.square")
        }
        // Apply the chosen control appearance while the enclosing button or link retains its action.
        .buttonStyle(WorkshopButtonStyle())
        // Expose a stable automation identifier; this is separate from the user-facing VoiceOver label.
        .accessibilityIdentifier("privacyPolicyWebsiteLink")
    }
}
