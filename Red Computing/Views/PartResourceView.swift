import SwiftUI

struct PartResourceView: View {
    private let viewModel: PartResourceViewModel

    init(part: Part) {
        viewModel = PartResourceViewModel(part: part)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(viewModel.part.detail).font(.caption).foregroundStyle(WorkshopTheme.secondaryText)
            Text(viewModel.part.name).font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(viewModel.part.technology).font(.subheadline).foregroundStyle(WorkshopTheme.secondaryText)
            if let url = viewModel.manufacturerURL {
                Link(destination: url) {
                    Label("Manufacturer resource", systemImage: "arrow.up.right")
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Manufacturer resource for \(viewModel.part.name)")
            }
            if let url = viewModel.cpuSupportURL {
                Link(destination: url) {
                    Text("Exact CPU support and BIOS list")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Exact CPU support and BIOS list for \(viewModel.part.name)")
            }
            NavigationLink {
                ArticleDetailView(article: viewModel.guideArticle)
            } label: {
                Label(viewModel.guideTitle, systemImage: "book")
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("\(viewModel.guideTitle) for \(viewModel.part.name)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .workshopCard()
    }
}
