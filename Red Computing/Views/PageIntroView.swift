// Provides a consistent page introduction with scalable title and supporting text.

import SwiftUI

struct PageIntroView: View {
    let eyebrow: String
    let title: String
    let subtitle: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(eyebrow, systemImage: icon)
                .font(.caption.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(WorkshopTheme.accent)
            Text(title)
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(WorkshopTheme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
    }
}
