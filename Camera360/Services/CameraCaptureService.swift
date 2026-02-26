import Foundation
import AVFoundation
import Combine

@MainActor
final class CameraCaptureService: NSObject, ObservableObject {
    enum CameraError: Error {
        case unavailable
        case permissionDenied
        case configurationFailed
        case captureFailed
    }

    @Published private(set) var exposureLocked = false
    @Published private(set) var focusLocked = false
    @Published private(set) var isConfigured = false

    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "camera360.session.queue")
    private let output = AVCapturePhotoOutput()
    private var device: AVCaptureDevice?

    private var pendingContinuation: CheckedContinuation<Data, Error>?

    func requestAccessIfNeeded() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            return await AVCaptureDevice.requestAccess(for: .video)
        default:
            return false
        }
    }

    func configure() async throws {
        if isConfigured { return }
        guard await requestAccessIfNeeded() else {
            throw CameraError.permissionDenied
        }

        try await withCheckedThrowingContinuation { continuation in
            sessionQueue.async { [weak self] in
                guard let self else { return }
                do {
                    self.session.beginConfiguration()
                    self.session.sessionPreset = .photo

                    guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                        throw CameraError.unavailable
                    }
                    self.device = camera

                    let input = try AVCaptureDeviceInput(device: camera)
                    if self.session.canAddInput(input) {
                        self.session.addInput(input)
                    }
                    if self.session.canAddOutput(self.output) {
                        self.session.addOutput(self.output)
                    }
                    self.output.isHighResolutionCaptureEnabled = true

                    self.session.commitConfiguration()

                    DispatchQueue.main.async {
                        self.isConfigured = true
                        continuation.resume()
                    }
                } catch {
                    self.session.commitConfiguration()
                    DispatchQueue.main.async {
                        continuation.resume(throwing: error)
                    }
                }
            }
        }
    }

    func startSession() {
        sessionQueue.async {
            if !self.session.isRunning {
                self.session.startRunning()
            }
        }
    }

    func stopSession() {
        sessionQueue.async {
            if self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    func autoLockAfterWarmup(delayMs: Int = 400) {
        Task {
            try? await Task.sleep(for: .milliseconds(delayMs))
            try? lockExposureAndFocus()
        }
    }

    func lockExposureAndFocus() throws {
        guard let device else { return }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        if device.isExposureModeSupported(.locked) {
            device.exposureMode = .locked
            exposureLocked = true
        }
        if device.isFocusModeSupported(.locked) {
            device.focusMode = .locked
            focusLocked = true
        }
    }

    func unlockExposureAndFocus() throws {
        guard let device else { return }
        try device.lockForConfiguration()
        defer { device.unlockForConfiguration() }

        if device.isExposureModeSupported(.continuousAutoExposure) {
            device.exposureMode = .continuousAutoExposure
            exposureLocked = false
        }
        if device.isFocusModeSupported(.continuousAutoFocus) {
            device.focusMode = .continuousAutoFocus
            focusLocked = false
        }
    }

    func capturePhoto(quality: Double) async throws -> Data {
        guard isConfigured else { throw CameraError.configurationFailed }

        let settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.jpeg])
        settings.photoQualityPrioritization = supportedPrioritization()
        if #available(iOS 16.0, *) {
            settings.maxPhotoDimensions = output.maxPhotoDimensions
        } else {
            settings.isHighResolutionPhotoEnabled = true
        }

        return try await withCheckedThrowingContinuation { continuation in
            pendingContinuation = continuation
            output.capturePhoto(with: settings, delegate: self)
        }
    }

    private func supportedPrioritization() -> AVCapturePhotoOutput.QualityPrioritization {
        let maxPriority = output.maxPhotoQualityPrioritization
        switch maxPriority {
        case .speed:
            return .speed
        case .balanced:
            return .balanced
        case .quality:
            return .quality
        @unknown default:
            return .balanced
        }
    }
}

extension CameraCaptureService: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        Task { @MainActor in
            if let error {
                pendingContinuation?.resume(throwing: error)
                pendingContinuation = nil
                return
            }
            guard let data = photo.fileDataRepresentation() else {
                pendingContinuation?.resume(throwing: CameraError.captureFailed)
                pendingContinuation = nil
                return
            }
            pendingContinuation?.resume(returning: data)
            pendingContinuation = nil
        }
    }
}
