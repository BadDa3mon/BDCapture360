import SwiftUI

struct ContentView: View {
    @StateObject private var coordinator = AppCoordinator()
    @State private var showAdvanced = false
    private let pageBackground = Color(red: 0.93, green: 0.94, blue: 0.96)
    private let brandBlue = Color(red: 0.01, green: 0.22, blue: 0.42)
    private let brandBlueSoft = Color(red: 0.09, green: 0.35, blue: 0.60)
    private let cardFill = Color(red: 0.95, green: 0.96, blue: 0.98)
    private let cardStroke = Color(red: 0.80, green: 0.84, blue: 0.90)
    private let textPrimary = Color(red: 0.06, green: 0.18, blue: 0.36)

    var body: some View {
        ZStack {
            Group {
                switch coordinator.route {
                case .setup:
                    setupView
                case .capture:
                    if let vm = coordinator.captureViewModel {
                        CaptureView(viewModel: vm, onBack: coordinator.resetToSetup, onFinish: coordinator.openSummary)
                    }
                case .summary:
                    if let vm = coordinator.captureViewModel {
                        SceneSummaryView(
                            viewModel: vm,
                            onBack: coordinator.backFromSummary,
                            onReshoot: coordinator.backToCapture,
                            onUpload: coordinator.openUpload
                        )
                    }
                case .upload:
                    if let uploadVM = coordinator.makeUploadViewModel() {
                        UploadStatusView(viewModel: uploadVM, onClose: coordinator.resetToSetup)
                    }
                }
            }

            if coordinator.isOpeningSavedScene && coordinator.route == .setup {
                openingOverlay
            }
        }
    }

    private var setupView: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    brandHeader

                    card {
                        Text("Scene Name")
                            .font(.headline)
                            .foregroundStyle(textPrimary)
                        TextField("Scene", text: $coordinator.sceneName)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 10)
                            .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .stroke(cardStroke, lineWidth: 1)
                            )
                            .tint(brandBlueSoft)
                            .foregroundStyle(textPrimary)
                    }

                    card {
                        HStack {
                            Text("Target grid")
                                .font(.headline)
                                .foregroundStyle(textPrimary)
                            Spacer()
                            Text("\(coordinator.grid.targets.count) shots")
                                .foregroundStyle(textPrimary.opacity(0.62))
                        }
                        Stepper("Yaw step: \(Int(coordinator.grid.yawStepDeg))°", value: $coordinator.grid.yawStepDeg, in: 15...90, step: 15)
                        Text("Pitches: \(coordinator.grid.pitchesDeg.map { String(Int($0)) }.joined(separator: ", "))")
                            .foregroundStyle(textPrimary.opacity(0.62))
                            .font(.footnote)
                        Text("Upload endpoint: http://10.210.100.100:3000")
                            .foregroundStyle(textPrimary.opacity(0.62))
                            .font(.footnote)
                    }
                    .tint(brandBlueSoft)

                    DisclosureGroup("Advanced capture settings", isExpanded: $showAdvanced) {
                        VStack(alignment: .leading, spacing: 8) {
                            Stepper("Threshold: \(String(format: "%.1f", coordinator.constants.thresholdDeg))°", value: $coordinator.constants.thresholdDeg, in: 1.0...5.0, step: 0.1)
                            Stepper("Dwell: \(coordinator.constants.dwellMs)ms", value: $coordinator.constants.dwellMs, in: 100...700, step: 50)
                            Stepper("Cooldown: \(coordinator.constants.cooldownMs)ms", value: $coordinator.constants.cooldownMs, in: 300...1200, step: 50)
                            Toggle("Auto capture", isOn: $coordinator.constants.autoCaptureEnabled)
                            Toggle("Auto lock AE/AF", isOn: $coordinator.constants.autoLockAEAF)
                        }
                        .padding(.top, 8)
                    }
                    .foregroundStyle(textPrimary)
                    .tint(brandBlueSoft)
                    .padding(14)
                    .background(cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(cardStroke, lineWidth: 1)
                    )

                    Button {
                        coordinator.startScene()
                    } label: {
                        Text("Begin capture")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .background(brandBlueSoft, in: Capsule())

                    savedScenesCard
                }
                .padding(16)
            }
            .background(pageBackground.ignoresSafeArea())
            .scrollContentBackground(.hidden)
            .onAppear {
                coordinator.reloadSavedScenes()
            }
        }
    }

    private var brandHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("EN")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("Capture 360")
                    .font(.headline.weight(.semibold))
            }
            .foregroundStyle(.white.opacity(0.94))

            Text("Guided photo sphere capture")
                .font(.title2.weight(.bold))
                .foregroundStyle(.white)
        }
        .padding(16)
        .background(
            LinearGradient(colors: [brandBlue, brandBlueSoft], startPoint: .leading, endPoint: .trailing),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(14)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(cardStroke, lineWidth: 1)
            )
            .foregroundStyle(textPrimary)
    }

    private var savedScenesCard: some View {
        card {
            HStack {
                Text("Saved Scenes")
                    .font(.headline)
                Spacer()
                Button("Refresh") { coordinator.reloadSavedScenes() }
                    .font(.footnote.weight(.semibold))
            }

            if coordinator.savedScenes.isEmpty {
                Text("No saved scenes yet.")
                    .font(.footnote)
                    .foregroundStyle(textPrimary.opacity(0.62))
            } else {
                ForEach(coordinator.savedScenes) { item in
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.scene.name)
                                .font(.subheadline.weight(.semibold))
                            Text("\(item.capturedCount) / \(item.totalCount) • \(item.isComplete ? "Complete" : "In progress")")
                                .font(.caption)
                                .foregroundStyle(textPrimary.opacity(0.62))
                        }
                        Spacer()
                        Button("Open") {
                            coordinator.openSavedScene(item)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(coordinator.isOpeningSavedScene)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var openingOverlay: some View {
        ZStack {
            Color.black.opacity(0.28).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("Opening scene...")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(textPrimary)
                if !coordinator.openingSavedSceneName.isEmpty {
                    Text(coordinator.openingSavedSceneName)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(textPrimary.opacity(0.78))
                }
                ProgressView(value: coordinator.openingSavedSceneProgress, total: 1)
                    .tint(brandBlueSoft)
                Text("\(Int((coordinator.openingSavedSceneProgress * 100).rounded()))%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(textPrimary.opacity(0.68))
            }
            .padding(16)
            .frame(maxWidth: 300, alignment: .leading)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(cardStroke, lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        }
        .transition(.opacity)
    }
}

#Preview {
    ContentView()
}
