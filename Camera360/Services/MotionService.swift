import Foundation
import CoreMotion
import simd

final class MotionService {
    private let manager = CMMotionManager()
    private let queue = OperationQueue()
    private let stateLock = NSLock()
    private var latestQuaternion: simd_quatd?
    private var referenceQuaternion: simd_quatd?

    var onSample: ((MotionSample) -> Void)?
    private(set) var latestSample: MotionSample?

    init() {
        queue.name = "camera360.motion.queue"
        queue.qualityOfService = .userInitiated
    }

    func start() {
        guard manager.isDeviceMotionAvailable else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(using: .xArbitraryCorrectedZVertical, to: queue) { [weak self] motion, _ in
            guard let self, let motion else { return }
            let currentQ = self.makeQuaternion(from: motion.attitude.quaternion)

            self.stateLock.lock()
            self.latestQuaternion = currentQ
            let refQ = self.referenceQuaternion
            self.stateLock.unlock()

            let relativeQ: simd_quatd
            if let refQ {
                // Current pose in the coordinate frame of the first shot.
                relativeQ = simd_inverse(refQ) * currentQ
            } else {
                relativeQ = currentQ
            }

            let forward = simd_normalize(relativeQ.act(SIMD3<Double>(0, 0, -1)))
            let up = simd_normalize(relativeQ.act(SIMD3<Double>(0, 1, 0)))

            // Reference frame: forward = -Z, right = +X, up = +Y.
            // Positive yaw = turn right, positive pitch = tilt up.
            let yaw = atan2(forward.x, -forward.z) * 180 / .pi
            let pitch = atan2(forward.y, max(1e-6, hypot(forward.x, forward.z))) * 180 / .pi
            let roll = atan2(up.x, up.y) * 180 / .pi
            let rr = motion.rotationRate
            let velocityDeg = sqrt(rr.x * rr.x + rr.y * rr.y + rr.z * rr.z) * 180 / .pi
            let sample = MotionSample(
                yawDeg: yaw,
                pitchDeg: pitch,
                rollDeg: roll,
                angularVelocityDeg: velocityDeg,
                timestamp: Date()
            )
            DispatchQueue.main.async {
                self.latestSample = sample
                self.onSample?(sample)
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
    }

    func setReferenceFromLatest() {
        stateLock.lock()
        referenceQuaternion = latestQuaternion
        stateLock.unlock()
    }

    func clearReference() {
        stateLock.lock()
        referenceQuaternion = nil
        stateLock.unlock()
    }

    private func makeQuaternion(from q: CMQuaternion) -> simd_quatd {
        simd_quatd(ix: q.x, iy: q.y, iz: q.z, r: q.w)
    }
}
