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
                    Label("Manufacturer Website (External)", systemImage: "arrow.up.right.square")
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Manufacturer website for \(viewModel.part.name), external resource")
            }
            if let url = viewModel.cpuSupportURL {
                Link(destination: url) {
                    Label("Exact CPU Support and BIOS List (External)", systemImage: "arrow.up.right.square")
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Exact CPU support and BIOS list for \(viewModel.part.name), external resource")
            }
            GuideLink(destination: GuideDestination(id: viewModel.guideArticle.id)) {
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
