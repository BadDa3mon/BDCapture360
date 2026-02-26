import Foundation
import Combine
import UIKit

@MainActor
final class CaptureViewModel: ObservableObject {
    private let manualCaptureMaxErrorDeg: Double = 12
    @Published private(set) var scene: SceneRecord
    @Published private(set) var targets: [CaptureTarget]
    @Published private(set) var capturedByIndex: [Int: CapturedFrame] = [:]
    @Published private(set) var currentMotion: MotionSample?
    @Published private(set) var isAnchored = false
    @Published private(set) var capturedPreviews: [Int: UIImage] = [:]
    @Published private(set) var postShotDriftDeg: Double = 0
    @Published private(set) var isPostShotStable = true

    @Published var selectedReshootIndex: Int?
    @Published var isCapturing = false
    @Published var isMovingTooFast = false
    @Published var aimErrorDeg: Double = .greatestFiniteMagnitude
    @Published var dwellProgress: Double = 0
    @Published var cameraError: String?

    let cameraService: CameraCaptureService
    let motionService: MotionService
    let sceneStore: SceneStore

    private var dwellStart: Date?
    private var lastCaptureAt: Date?
    private var lastShotMotion: MotionSample?
    private var holdGuidanceUntil: Date?
    private var nextTargetIndex: Int = 0

    var currentTargetIndex: Int {
        if let selectedReshootIndex {
            return selectedReshootIndex
        }
        return min(nextTargetIndex, max(0, targets.count - 1))
    }

    var currentTarget: CaptureTarget { targets[currentTargetIndex] }
    var completedCount: Int { capturedByIndex.count }
    var totalCount: Int { targets.count }
    var progress: Double { totalCount == 0 ? 0 : Double(completedCount) / Double(totalCount) }
    var isComplete: Bool { completedCount == totalCount }
    var shotOrdinalText: String { "\(min(currentTargetIndex + 1, totalCount)) of \(totalCount)" }
    var activeDotIndex: Int { currentTargetIndex % 8 }
    var targetAnglesText: String {
        "\(Int(currentTarget.yawDeg.rounded()))° / \(Int(currentTarget.pitchDeg.rounded()))°"
    }
    var liveAnglesText: String {
        guard let motion = currentMotion else { return "-- / --" }
        return "\(Int(motion.yawDeg.rounded()))° / \(Int(motion.pitchDeg.rounded()))°"
    }
    var deltaText: String {
        guard let motion = currentMotion else { return "-- / --" }
        let yawDelta = AngleMath.signedShortestYawDeltaDeg(from: motion.yawDeg, to: currentTarget.yawDeg)
        let pitchDelta = currentTarget.pitchDeg - motion.pitchDeg
        return "\(Int(yawDelta.rounded()))° / \(Int(pitchDelta.rounded()))°"
    }
    var yawDeltaDeg: Double {
        guard let motion = currentMotion else { return 0 }
        return AngleMath.signedShortestYawDeltaDeg(from: motion.yawDeg, to: currentTarget.yawDeg)
    }
    var pitchDeltaDeg: Double {
        guard let motion = currentMotion else { return 0 }
        return currentTarget.pitchDeg - motion.pitchDeg
    }
    var captureHint: String {
        if isComplete {
            return "Capture complete. Opening summary..."
        }
        if isMovingTooFast {
            return "Rotate slower. Auto-shot is blocked at high speed."
        }
        if !isPostShotStable {
            return "Hold still. Orientation drift detected after shot."
        }
        if let holdGuidanceUntil, Date() < holdGuidanceUntil {
            return "Shot saved. Stabilizing orientation..."
        }
        if aimErrorDeg <= scene.constants.thresholdDeg {
            return "In target zone. Hold for auto-shot."
        }
        return "Move phone by Delta to reach target."
    }
    var directionHint: String {
        if isComplete {
            return "Capture complete"
        }
        if !isAnchored {
            return "Take first photo from start point"
        }
        guard let motion = currentMotion else { return "Move to target" }
        let yawDelta = AngleMath.signedShortestYawDeltaDeg(from: motion.yawDeg, to: currentTarget.yawDeg)
        let pitchDelta = currentTarget.pitchDeg - motion.pitchDeg
        if abs(yawDelta) <= scene.constants.thresholdDeg && abs(pitchDelta) <= scene.constants.thresholdDeg {
            return "Hold still"
        }
        if abs(yawDelta) >= abs(pitchDelta) {
            return yawDelta > 0
                ? "Turn right \(Int(abs(yawDelta).rounded()))°"
                : "Turn left \(Int(abs(yawDelta).rounded()))°"
        }
        return pitchDelta > 0
            ? "Tilt up \(Int(abs(pitchDelta).rounded()))°"
            : "Tilt down \(Int(abs(pitchDelta).rounded()))°"
    }

    init(scene: SceneRecord, cameraService: CameraCaptureService, motionService: MotionService, sceneStore: SceneStore) {
        self.scene = scene
        self.targets = scene.grid.targets
        self.cameraService = cameraService
        self.motionService = motionService
        self.sceneStore = sceneStore

        self.motionService.onSample = { [weak self] sample in
            self?.handleMotion(sample)
        }
    }

    func onAppear() async {
        do {
            try await cameraService.configure()
            cameraService.startSession()
            motionService.clearReference()
            motionService.start()
            if scene.constants.autoLockAEAF {
                cameraService.autoLockAfterWarmup()
            }
        } catch {
            cameraError = "Camera setup failed: \(error.localizedDescription)"
        }
    }

    func onDisappear() {
        motionService.stop()
        cameraService.stopSession()
    }

    func toggleAFAELock() {
        do {
            if cameraService.exposureLocked || cameraService.focusLocked {
                try cameraService.unlockExposureAndFocus()
            } else {
                try cameraService.lockExposureAndFocus()
            }
        } catch {
            cameraError = "AE/AF lock error: \(error.localizedDescription)"
        }
    }

    func captureManual() {
        Task { await captureShot() }
    }

    func undoLastCapture() {
        guard let highest = capturedByIndex.keys.max() else { return }
        capturedByIndex.removeValue(forKey: highest)
        capturedPreviews.removeValue(forKey: highest)
        nextTargetIndex = min(highest, max(0, targets.count - 1))
        if capturedByIndex.isEmpty {
            isAnchored = false
            motionService.clearReference()
            nextTargetIndex = 0
        }
        Task { try? sceneStore.writeManifest(scene: scene, frames: Array(capturedByIndex.values)) }
    }

    func clearReshootSelection() {
        selectedReshootIndex = nil
    }

    func restoreFromStoredManifest(progress: @escaping (Double) -> Void = { _ in }) async {
        progress(0)
        let sceneID = scene.id
        let targetsCount = targets.count
        let store = sceneStore

        let loaded = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                guard let manifest = try? store.loadManifest(sceneID: sceneID) else {
                    continuation.resume(returning: ([Int: CapturedFrame](), [Int: UIImage]()))
                    return
                }

                var restored: [Int: CapturedFrame] = [:]
                var previews: [Int: UIImage] = [:]
                let validFrames = manifest.images.filter { $0.targetIndex >= 0 && $0.targetIndex < targetsCount }
                let total = max(validFrames.count, 1)

                for (offset, frame) in validFrames.enumerated() {
                    restored[frame.targetIndex] = frame
                    let url = store.sceneDirectory(for: sceneID).appendingPathComponent(frame.file)
                    if let data = try? Data(contentsOf: url),
                       let image = UIImage(data: data),
                       let thumb = image.preparingThumbnail(of: CGSize(width: 240, height: 180)) {
                        previews[frame.targetIndex] = thumb
                    }
                    let fraction = Double(offset + 1) / Double(total)
                    DispatchQueue.main.async {
                        progress(fraction)
                    }
                }

                continuation.resume(returning: (restored, previews))
            }
        }

        capturedByIndex = loaded.0
        capturedPreviews = loaded.1
        isAnchored = !loaded.0.isEmpty
        nextTargetIndex = targets.indices.first(where: { loaded.0[$0] == nil }) ?? targets.count
        selectedReshootIndex = nil
        postShotDriftDeg = 0
        isPostShotStable = true
        progress(1)
    }

    private func handleMotion(_ sample: MotionSample) {
        currentMotion = sample
        if let lastShotMotion {
            postShotDriftDeg = AngleMath.angularDistanceDeg(
                yawA: sample.yawDeg,
                pitchA: sample.pitchDeg,
                yawB: lastShotMotion.yawDeg,
                pitchB: lastShotMotion.pitchDeg
            )
            isPostShotStable = postShotDriftDeg <= 3.0
        } else {
            postShotDriftDeg = 0
            isPostShotStable = true
        }

        if !isAnchored {
            aimErrorDeg = 0
            isMovingTooFast = false
            dwellProgress = 0
            return
        }

        if isComplete {
            aimErrorDeg = 0
            isMovingTooFast = false
            dwellProgress = 0
            return
        }

        if let holdGuidanceUntil, sample.timestamp < holdGuidanceUntil {
            aimErrorDeg = 0
            isMovingTooFast = false
            dwellProgress = 0
            return
        }

        let target = currentTarget

        let distance = AngleMath.angularDistanceDeg(
            yawA: sample.yawDeg,
            pitchA: sample.pitchDeg,
            yawB: target.yawDeg,
            pitchB: target.pitchDeg
        )
        aimErrorDeg = distance

        let constants = scene.constants
        isMovingTooFast = sample.angularVelocityDeg > constants.maxAngularVelocityDeg

        let insideThreshold = distance <= constants.thresholdDeg && !isMovingTooFast
        if insideThreshold {
            if dwellStart == nil { dwellStart = sample.timestamp }
            let elapsedMs = sample.timestamp.timeIntervalSince(dwellStart!) * 1000
            dwellProgress = min(1.0, elapsedMs / Double(constants.dwellMs))
            let cooldownPassed = lastCaptureAt.map { sample.timestamp.timeIntervalSince($0) * 1000 >= Double(constants.cooldownMs) } ?? true
            if constants.autoCaptureEnabled && elapsedMs >= Double(constants.dwellMs) && cooldownPassed {
                dwellStart = nil
                dwellProgress = 0
                Task { await captureShot() }
            }
        } else {
            dwellStart = nil
            dwellProgress = 0
        }
    }

    private func captureShot() async {
        guard !isCapturing else { return }
        if isAnchored && !isComplete && aimErrorDeg > manualCaptureMaxErrorDeg {
            cameraError = "Align closer to target (Delta <= \(Int(manualCaptureMaxErrorDeg))°) before shot."
            return
        }
        let motion = currentMotion ?? MotionSample(
            yawDeg: .zero,
            pitchDeg: .zero,
            rollDeg: .zero,
            angularVelocityDeg: .zero,
            timestamp: Date()
        )

        isCapturing = true
        defer { isCapturing = false }

        do {
            let data = try await cameraService.capturePhoto(quality: scene.constants.jpegQuality)
            let index = currentTargetIndex
            let relativePath = try sceneStore.saveFrameData(data, sceneID: scene.id, targetIndex: index)

            let frame = CapturedFrame(
                targetIndex: index,
                file: relativePath,
                yawDeg: isAnchored ? motion.yawDeg : 0,
                pitchDeg: isAnchored ? motion.pitchDeg : 0,
                rollDeg: isAnchored ? motion.rollDeg : 0,
                timestampUTC: Date(),
                exposureLocked: cameraService.exposureLocked,
                focusLocked: cameraService.focusLocked
            )
            capturedByIndex[index] = frame
            lastShotMotion = motion
            postShotDriftDeg = 0
            isPostShotStable = true
            holdGuidanceUntil = Date().addingTimeInterval(0.4)
            if let thumb = makePreview(from: data) {
                capturedPreviews[index] = thumb
            }
            try sceneStore.writeManifest(scene: scene, frames: Array(capturedByIndex.values))
            lastCaptureAt = Date()
            if !isAnchored {
                motionService.setReferenceFromLatest()
                isAnchored = true
                let resetSample = MotionSample(
                    yawDeg: 0,
                    pitchDeg: 0,
                    rollDeg: motion.rollDeg,
                    angularVelocityDeg: motion.angularVelocityDeg,
                    timestamp: Date()
                )
                currentMotion = resetSample
                lastShotMotion = resetSample
                holdGuidanceUntil = Date().addingTimeInterval(0.6)
            }
            if selectedReshootIndex == nil {
                nextTargetIndex = min(index + 1, targets.count)
            }
            selectedReshootIndex = nil
        } catch {
            cameraError = "Capture failed: \(error.localizedDescription)"
        }
    }

    private func makePreview(from data: Data) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        if let thumb = image.preparingThumbnail(of: CGSize(width: 240, height: 180)) {
            return thumb
        }
        return image
    }

}
