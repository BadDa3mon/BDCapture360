import SwiftUI
import Combine

@MainActor
final class UploadStatusViewModel: ObservableObject {
    enum State {
        case idle
        case uploading
        case polling
        case done(StitchJobStatus)
        case failed(String)
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var jobStatus: StitchJobStatus?

    private let sceneID: UUID
    private let sceneStore: SceneStore
    private let apiClient: StitchAPIClient

    init(sceneID: UUID, sceneStore: SceneStore, apiClient: StitchAPIClient) {
        self.sceneID = sceneID
        self.sceneStore = sceneStore
        self.apiClient = apiClient
    }

    func startUpload() {
        Task {
            do {
                state = .uploading
                let jobID = try await apiClient.uploadScene(sceneID: sceneID, sceneStore: sceneStore)
                state = .polling
                try await poll(jobID: jobID)
            } catch {
                state = .failed(error.localizedDescription)
            }
        }
    }

    private func poll(jobID: String) async throws {
        var delay = 2.0
        while true {
            let status = try await apiClient.getJobStatus(jobID: jobID)
            jobStatus = status

            switch status.status {
            case "done":
                state = .done(status)
                return
            case "failed":
                state = .failed(status.message ?? "Server failed")
                return
            default:
                try await Task.sleep(for: .seconds(delay))
                delay = min(10.0, delay + 1.0)
            }
        }
    }
}

struct UploadStatusView: View {
    @StateObject var viewModel: UploadStatusViewModel
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                switch viewModel.state {
                case .idle:
                    Text("Ready to upload")
                        .font(.headline)
                case .uploading:
                    Label("Uploading scene package...", systemImage: "arrow.up.doc")
                case .polling:
                    Label("Processing on server...", systemImage: "gearshape.2")
                case .done(let status):
                    Label("Done", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    resultBlock(status: status)
                case .failed(let message):
                    Label("Failed", systemImage: "xmark.octagon.fill")
                        .foregroundStyle(.red)
                    Text(message)
                }

                if case .uploading = viewModel.state {
                    ProgressView()
                }
                if case .polling = viewModel.state {
                    ProgressView(value: viewModel.jobStatus?.progress ?? 0)
                    Text(viewModel.jobStatus?.message ?? "Waiting for server status")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                HStack {
                    Button("Close") { onClose() }
                    Spacer()
                    Button("Start") { viewModel.startUpload() }
                        .buttonStyle(.borderedProminent)
                        .disabled({
                            if case .idle = viewModel.state { return false }
                            return true
                        }())
                }
            }
            .padding(16)
            .navigationTitle("Upload")
        }
    }

    @ViewBuilder
    private func resultBlock(status: StitchJobStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let resultURL = status.resultURL {
                Link(destination: resultURL) { Text("Open result") }
            }
            if let previewURL = status.previewURL {
                Link(destination: previewURL) { Text("Open preview") }
            }
            if let width = status.width, let height = status.height {
                Text("Resolution: \(width)x\(height)")
                    .font(.footnote)
            }
        }
    }
}
