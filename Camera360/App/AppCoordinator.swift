import Foundation
import Combine

@MainActor
final class AppCoordinator: ObservableObject {
    enum Route {
        case setup
        case capture
        case summary
        case upload
    }

    @Published var route: Route = .setup
    @Published var sceneName: String = "My 360 Scene"

    @Published var grid = CaptureGridConfig()
    @Published var constants = CaptureConstants()
    @Published var savedScenes: [SceneStore.SavedSceneSummary] = []
    @Published var isOpeningSavedScene = false
    @Published var openingSavedSceneName: String = ""
    @Published var openingSavedSceneProgress: Double = 0

    var captureViewModel: CaptureViewModel?
    private var summaryOpenedFromSavedList = false

    private let sceneStore = SceneStore()
    private let cameraService = CameraCaptureService()
    private let motionService = MotionService()

    func startScene() {
        do {
            let scene = try sceneStore.createScene(name: sceneName.isEmpty ? "Scene" : sceneName, grid: grid, constants: constants)
            captureViewModel = CaptureViewModel(
                scene: scene,
                cameraService: cameraService,
                motionService: motionService,
                sceneStore: sceneStore
            )
            route = .capture
            reloadSavedScenes()
        } catch {
            route = .setup
        }
    }

    func reloadSavedScenes() {
        savedScenes = sceneStore.listSavedScenes()
    }

    func openSavedScene(_ summary: SceneStore.SavedSceneSummary) {
        guard !isOpeningSavedScene else { return }
        isOpeningSavedScene = true
        openingSavedSceneName = summary.scene.name
        openingSavedSceneProgress = 0

        Task {
            let vm = CaptureViewModel(
                scene: summary.scene,
                cameraService: cameraService,
                motionService: motionService,
                sceneStore: sceneStore
            )
            await vm.restoreFromStoredManifest { [weak self] progress in
                self?.openingSavedSceneProgress = progress
            }
            captureViewModel = vm
            summaryOpenedFromSavedList = true
            route = .summary
            isOpeningSavedScene = false
        }
    }

    func openSummary() {
        summaryOpenedFromSavedList = false
        route = .summary
    }

    func backToCapture() {
        route = .capture
    }

    func backFromSummary() {
        route = summaryOpenedFromSavedList ? .setup : .capture
    }

    func openUpload() {
        route = .upload
    }

    func resetToSetup() {
        route = .setup
        captureViewModel = nil
        summaryOpenedFromSavedList = false
        isOpeningSavedScene = false
        openingSavedSceneProgress = 0
        openingSavedSceneName = ""
        reloadSavedScenes()
    }

    func makeUploadViewModel() -> UploadStatusViewModel? {
        guard let captureViewModel else { return nil }
        let baseURL = URL(string: "http://10.210.100.100:3000")!
        return UploadStatusViewModel(
            sceneID: captureViewModel.scene.id,
            sceneStore: sceneStore,
            apiClient: StitchAPIClient(baseURL: baseURL)
        )
    }
}
