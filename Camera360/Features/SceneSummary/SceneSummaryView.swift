import SwiftUI

struct SceneSummaryView: View {
    @ObservedObject var viewModel: CaptureViewModel
    let onBack: () -> Void
    let onReshoot: () -> Void
    let onUpload: () -> Void

    private let columns = [GridItem(.adaptive(minimum: 102), spacing: 10)]
    private let pageBackground = Color(red: 0.93, green: 0.94, blue: 0.96)
    private let brandBlue = Color(red: 0.01, green: 0.22, blue: 0.42)
    private let brandBlueSoft = Color(red: 0.09, green: 0.35, blue: 0.60)
    private let cardFill = Color(red: 0.95, green: 0.96, blue: 0.98)
    private let cardStroke = Color(red: 0.80, green: 0.84, blue: 0.90)
    private let textPrimary = Color(red: 0.06, green: 0.18, blue: 0.36)

    var body: some View {
        ZStack {
            pageBackground.ignoresSafeArea()

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    topBar
                    summaryCard

                    Text("Tap any tile to select frame for reshoot.")
                        .font(.footnote)
                        .foregroundStyle(textPrimary.opacity(0.65))

                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(Array(viewModel.targets.enumerated()), id: \.offset) { idx, target in
                            tile(index: idx, target: target)
                        }
                    }
                    .padding(.bottom, 8)
                }
                .padding(16)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                HStack {
                    Text(viewModel.selectedReshootIndex.map { "Selected: #\($0 + 1)" } ?? "No frame selected")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(textPrimary.opacity(0.75))
                    Spacer()
                }

                VStack(spacing: 10) {
                    HStack(spacing: 12) {
                        Button("Reshoot") {
                            onReshoot()
                        }
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(viewModel.selectedReshootIndex == nil ? .white.opacity(0.75) : .white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            (viewModel.selectedReshootIndex == nil ? Color.gray.opacity(0.55) : brandBlueSoft),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(
                                viewModel.selectedReshootIndex == nil ? Color.gray.opacity(0.35) : brandBlue,
                                lineWidth: 1
                            )
                        )
                        .disabled(viewModel.selectedReshootIndex == nil)

                        Button("Upload") {
                            onUpload()
                        }
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(.white.opacity(viewModel.isComplete ? 1 : 0.65))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(brandBlueSoft.opacity(viewModel.isComplete ? 1 : 0.45), in: Capsule())
                        .disabled(!viewModel.isComplete)
                    }
                }
            }
            .padding(16)
            .background(.ultraThinMaterial)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button {
                onBack()
            } label: {
                Label("Back", systemImage: "chevron.left")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(brandBlue, in: Capsule())
            }
            Spacer()
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Scene Summary")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(textPrimary)

            Text(viewModel.scene.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(textPrimary)

            Text("\(viewModel.completedCount) / \(viewModel.totalCount) captured")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(textPrimary.opacity(0.72))

            Text("Grid: yaw \(Int(viewModel.scene.grid.yawStepDeg))°, pitch \(viewModel.scene.grid.pitchesDeg.map { String(Int($0)) }.joined(separator: ", "))")
                .font(.footnote)
                .foregroundStyle(textPrimary.opacity(0.6))
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(cardStroke, lineWidth: 1)
        )
    }

    private func tile(index: Int, target: CaptureTarget) -> some View {
        let isCaptured = viewModel.capturedByIndex[index] != nil
        let isSelected = viewModel.selectedReshootIndex == index

        return Button {
            viewModel.selectedReshootIndex = isSelected ? nil : index
        } label: {
            ZStack(alignment: .bottomLeading) {
                if let preview = viewModel.capturedPreviews[index] {
                    Image(uiImage: preview)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity, minHeight: 94, maxHeight: 94)
                        .clipped()
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white)
                        .overlay(
                            Image(systemName: "photo")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(textPrimary.opacity(0.35))
                        )
                }

                LinearGradient(
                    colors: [.black.opacity(0.58), .clear],
                    startPoint: .bottom,
                    endPoint: .top
                )

                VStack(alignment: .leading, spacing: 1) {
                    Text("#\(index + 1)")
                        .font(.caption.weight(.bold))
                    Text(target.label)
                        .font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.white)
                .padding(8)
            }
            .frame(maxWidth: .infinity, minHeight: 94, maxHeight: 94)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isCaptured ? Color.green.opacity(0.14) : Color.white)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(
                        isSelected ? brandBlueSoft : (isCaptured ? Color.green.opacity(0.75) : cardStroke),
                        lineWidth: isSelected ? 2.4 : 1
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
