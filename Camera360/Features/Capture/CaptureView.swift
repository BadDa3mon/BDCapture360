import SwiftUI

struct CaptureView: View {
    @ObservedObject var viewModel: CaptureViewModel
    let onBack: () -> Void
    let onFinish: () -> Void

    var body: some View {
        ZStack {
            CameraPreviewView(session: viewModel.cameraService.session)
                .ignoresSafeArea()

            LinearGradient(
                colors: [.black.opacity(0.58), .clear, .black.opacity(0.62)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            CaptureOverlayView(
                targets: viewModel.targets,
                capturedPreviews: viewModel.capturedPreviews,
                currentTarget: viewModel.currentTarget,
                currentYawDeg: viewModel.currentMotion?.yawDeg ?? 0,
                currentPitchDeg: viewModel.currentMotion?.pitchDeg ?? 0,
                errorDeg: viewModel.aimErrorDeg,
                thresholdDeg: viewModel.scene.constants.thresholdDeg,
                dwellProgress: viewModel.dwellProgress,
                directionHint: viewModel.directionHint,
                instructionText: viewModel.isAnchored
                    ? "Shoot all photos from the same spot as your initial photo."
                    : "Take the first photo. This sets the start point for all next targets.",
                progressValue: viewModel.progress,
                progressText: viewModel.shotOrdinalText,
                showTargets: viewModel.isAnchored,
                nowAnglesText: viewModel.liveAnglesText,
                targetAnglesText: viewModel.targetAnglesText,
                deltaAnglesText: viewModel.deltaText,
                driftText: "Drift: \(Int(viewModel.postShotDriftDeg.rounded()))°",
                driftIsStable: viewModel.isPostShotStable
            )

            topButtons
            bottomButtons
        }
        .task { await viewModel.onAppear() }
        .onChange(of: viewModel.isComplete) { _, isComplete in
            if isComplete {
                onFinish()
            }
        }
        .onDisappear { viewModel.onDisappear() }
        .alert("Capture error", isPresented: .constant(viewModel.cameraError != nil), actions: {
            Button("OK") { viewModel.cameraError = nil }
        }, message: {
            Text(viewModel.cameraError ?? "")
        })
    }

    private var topButtons: some View {
        VStack {
            HStack {
                circleButton(system: "arrow.backward", tint: .black, bg: Color(red: 0.67, green: 0.81, blue: 0.98), action: onBack)
                Spacer()
                circleButton(system: "xmark", tint: .black, bg: Color.red.opacity(0.95), action: onFinish)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            Spacer()
        }
    }

    private var bottomButtons: some View {
        VStack {
            Spacer()
            HStack(spacing: 10) {
                actionButton(title: "Undo", system: "arrow.uturn.backward", tint: .white) {
                    viewModel.undoLastCapture()
                }
                .disabled(viewModel.completedCount == 0)

                actionButton(title: viewModel.isCapturing ? "Capturing" : (viewModel.isAnchored ? "Shot" : "Start"), system: "camera.fill", tint: .cyan) {
                    viewModel.captureManual()
                }
                .disabled(viewModel.isCapturing)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 96)
        }
    }

    private func circleButton(system: String, tint: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: system)
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 52, height: 52)
                .background(bg, in: Circle())
        }
    }

    private func actionButton(title: String, system: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: system)
                .font(.headline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(tint.opacity(0.30), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(tint.opacity(0.88), lineWidth: 1)
                )
        }
    }
}
