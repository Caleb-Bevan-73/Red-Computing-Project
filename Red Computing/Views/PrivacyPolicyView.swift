// Composes the complete offline policy inside the caller's existing navigation stack.

import SwiftUI

struct PrivacyPolicyView: View {
    @State private var viewModel = PrivacyPolicyViewModel()
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                switch viewModel.state {
                case .loading:
                    ProgressView("Loading Privacy Policy")
                case let .available(policy, sections):
                    PrivacyPolicyContentView(policy: policy, sections: sections, websiteURL: viewModel.websiteURL)
                case .unavailable:
                    ContentUnavailableView("Privacy Policy Unavailable", systemImage: "doc.text",
                                           description: Text("The bundled policy could not be read. You can open the privacy policy on the website."))
                        .accessibilityIdentifier("privacyPolicyUnavailable")
                    if let url = viewModel.websiteURL { PrivacyPolicyWebsiteLink(url: url) }
                }
            }
            .padding(.vertical, 24)
            .padding(.horizontal, dynamicTypeSize.isAccessibilitySize ? 12 : 24)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .accessibilityIdentifier("privacyPolicyScroll")
        // Match Learn’s reading viewport spacing so prose stays outside translucent system bars.
        .padding(.vertical, 16)
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
        // Defer the small local read until the reader appears, outside repeated view initialization.
        .task { viewModel.loadIfNeeded() }
    }
}

private struct PrivacyPolicyContentView: View {
    let policy: PrivacyPolicy
    let sections: [PrivacyPolicyViewModel.ReadingSection]
    let websiteURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text(verbatim: policy.title)
                    .font(.title.bold())
                    .accessibilityHeading(.h1)
                    .accessibilityIdentifier("privacyPolicyTitle")
                Text(verbatim: "Effective date: " + policy.effectiveDate)
                    .accessibilityIdentifier("privacyPolicyEffectiveDate")
                Text(verbatim: "Publisher: " + policy.publisher)
                Text("Privacy contact:")
                if let url = policy.contactURL {
                    Link(destination: url) { Text(verbatim: policy.email) }
                        .buttonStyle(WorkshopButtonStyle())
                        .accessibilityLabel(Text(verbatim: "Email privacy contact: " + policy.email))
                        .accessibilityIdentifier("privacyPolicyContactLink")
                }
            }
            if let url = websiteURL { PrivacyPolicyWebsiteLink(url: url) }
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

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(verbatim: section.id)
                .font(.title2.bold())
                .accessibilityHeading(.h2)
            ForEach(section.paragraphs) { paragraph in
                Text(verbatim: paragraph.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct PrivacyPolicyWebsiteLink: View {
    let url: URL

    var body: some View {
        // The website opens only on request; the native policy never depends on its availability.
        Link(destination: url) {
            Label("Open Privacy Policy on Website", systemImage: "arrow.up.right.square")
        }
        .buttonStyle(WorkshopButtonStyle())
        .accessibilityIdentifier("privacyPolicyWebsiteLink")
    }
}
