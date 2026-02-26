import SwiftUI

struct CaptureOverlayView: View {
    let targets: [CaptureTarget]
    let capturedPreviews: [Int: UIImage]
    let currentTarget: CaptureTarget
    let currentYawDeg: Double
    let currentPitchDeg: Double

    let errorDeg: Double
    let thresholdDeg: Double
    let dwellProgress: Double
    let directionHint: String
    let instructionText: String
    let progressValue: Double
    let progressText: String
    let showTargets: Bool
    let nowAnglesText: String
    let targetAnglesText: String
    let deltaAnglesText: String
    let driftText: String
    let driftIsStable: Bool

    private let yawFovDeg: Double = 130
    private let pitchFovDeg: Double = 96

    var body: some View {
        GeometryReader { geo in
            let frameW = geo.size.width * 0.72
            let frameH = geo.size.height * 0.46
            let frameRect = CGRect(
                x: (geo.size.width - frameW) / 2,
                y: (geo.size.height - frameH) / 2 - 28,
                width: frameW,
                height: frameH
            )

            ZStack {
                Color.black.opacity(0.88).ignoresSafeArea()

                if showTargets {
                    ForEach(capturedPreviews.keys.sorted(), id: \.self) { index in
                        if let img = capturedPreviews[index], index < targets.count {
                            ghostImage(img: img, target: targets[index], in: frameRect)
                        }
                    }
                }

                outsideMask(frameRect: frameRect, in: geo.size)

                Rectangle()
                    .stroke(Color.white.opacity(0.80), lineWidth: 1.5)
                    .frame(width: frameW, height: frameH)
                    .position(x: frameRect.midX, y: frameRect.midY)

                telemetryBlock
                    .position(x: frameRect.maxX - 8, y: frameRect.minY - 26)

                if showTargets {
                    activeTargetMarker(in: frameRect)
                }

                reticle
                    .position(x: frameRect.midX, y: frameRect.midY)

                VStack(spacing: 6) {
                    Text(directionHint)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                    Text(instructionText)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.90))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 320)
                }
                .position(x: geo.size.width / 2, y: frameRect.maxY + 52)

                VStack(spacing: 8) {
                    ProgressView(value: progressValue)
                        .tint(Color(red: 0.58, green: 0.83, blue: 1.0))
                    HStack {
                        Spacer()
                        Text(progressText)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(.white)
                    }
                }
                .padding(.horizontal, 24)
                .position(x: geo.size.width / 2, y: geo.size.height - 62)
            }
        }
        .allowsHitTesting(false)
    }

    private var telemetryBlock: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("Now: \(nowAnglesText)")
            Text("Target: \(targetAnglesText)")
            Text("Delta: \(deltaAnglesText)")
            Text(driftText)
                .foregroundStyle(driftIsStable ? Color.green.opacity(0.95) : Color.yellow.opacity(0.95))
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(.white.opacity(0.95))
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(Color.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func activeTargetMarker(in frameRect: CGRect) -> some View {
        let (nx, ny) = projectedNormalized(target: currentTarget)

        let xRaw = frameRect.minX + frameRect.width * nx
        let yRaw = frameRect.minY + frameRect.height * ny

        let margin: CGFloat = 16
        let x = min(max(xRaw, frameRect.minX + margin), frameRect.maxX - margin)
        let y = min(max(yRaw, frameRect.minY + margin), frameRect.maxY - margin)

        return ZStack {
            Circle()
                .fill(Color.cyan.opacity(0.84))
                .frame(width: 42, height: 42)
                .overlay(Circle().stroke(Color.white.opacity(0.9), lineWidth: 1))
                .position(x: x, y: y)

            if x != xRaw || y != yRaw {
                Image(systemName: "arrowtriangle.right.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.cyan)
                    .rotationEffect(.degrees(directionDegrees(from: CGPoint(x: frameRect.midX, y: frameRect.midY), to: CGPoint(x: xRaw, y: yRaw))))
                    .position(x: frameRect.midX, y: frameRect.minY - 16)
            }
        }
    }

    @ViewBuilder
    private func ghostImage(img: UIImage, target: CaptureTarget, in frameRect: CGRect) -> some View {
        let (nx, ny) = projectedNormalized(target: target)
        let x = frameRect.minX + frameRect.width * nx
        let y = frameRect.minY + frameRect.height * ny
        let tile = ghostTileSize(in: frameRect)
        if nx >= -0.4 && nx <= 1.4 && ny >= -0.4 && ny <= 1.4 {
            Image(uiImage: img)
                .resizable()
                .scaledToFill()
                .frame(width: tile.width, height: tile.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(0.26), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.25), radius: 8, x: 0, y: 2)
                .opacity(0.90)
                .position(x: x, y: y)
        }
    }

    private func ghostTileSize(in frameRect: CGRect) -> CGSize {
        let yawSpacing = estimatedYawStep()
        let pitchSpacing = estimatedPitchStep()
        let yawPx = frameRect.width * (yawSpacing / yawFovDeg)
        let pitchPx = frameRect.height * (pitchSpacing / pitchFovDeg)

        let width = max(170, min(frameRect.width * 0.92, yawPx * 2.7))
        let heightFromAspect = width * 0.70
        let height = max(118, min(frameRect.height * 0.66, max(heightFromAspect, pitchPx * 2.0)))
        return CGSize(width: width, height: height)
    }

    private func estimatedYawStep() -> Double {
        let yaws = Array(Set(targets.map { AngleMath.normalizeYaw($0.yawDeg) })).sorted()
        guard yaws.count > 1 else { return 30 }
        var minStep = 360.0
        for idx in 0..<(yaws.count - 1) {
            minStep = min(minStep, yaws[idx + 1] - yaws[idx])
        }
        minStep = min(minStep, 360 - yaws.last! + yaws.first!)
        return max(5, minStep)
    }

    private func estimatedPitchStep() -> Double {
        let pitches = Array(Set(targets.map { $0.pitchDeg })).sorted()
        guard pitches.count > 1 else { return 30 }
        var minStep = Double.greatestFiniteMagnitude
        for idx in 0..<(pitches.count - 1) {
            minStep = min(minStep, abs(pitches[idx + 1] - pitches[idx]))
        }
        return max(5, minStep)
    }

    private func projectedNormalized(target: CaptureTarget) -> (Double, Double) {
        let deltaYaw = AngleMath.signedShortestYawDeltaDeg(from: currentYawDeg, to: target.yawDeg)
        let deltaPitch = target.pitchDeg - currentPitchDeg
        let nx = 0.5 + (deltaYaw / yawFovDeg)
        let ny = 0.5 - (deltaPitch / pitchFovDeg)
        return (nx, ny)
    }

    private func directionDegrees(from start: CGPoint, to end: CGPoint) -> Double {
        let dx = end.x - start.x
        let dy = end.y - start.y
        return (atan2(dy, dx) * 180 / .pi) + 90
    }

    private var reticle: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.92), lineWidth: 6)
                .frame(width: 102, height: 102)

            Circle()
                .trim(from: 0, to: dwellProgress)
                .stroke(
                    errorDeg <= thresholdDeg ? Color.green : Color.cyan,
                    style: StrokeStyle(lineWidth: 6, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 102, height: 102)

            Circle()
                .fill(Color.cyan.opacity(0.24))
                .frame(width: 78, height: 78)
        }
    }

    private func outsideMask(frameRect: CGRect, in size: CGSize) -> some View {
        ZStack {
            Rectangle()
                .fill(Color.black.opacity(0.58))
                .frame(width: size.width, height: max(0, frameRect.minY))
                .position(x: size.width / 2, y: max(0, frameRect.minY) / 2)

            Rectangle()
                .fill(Color.black.opacity(0.58))
                .frame(width: size.width, height: max(0, size.height - frameRect.maxY))
                .position(x: size.width / 2, y: frameRect.maxY + max(0, size.height - frameRect.maxY) / 2)

            Rectangle()
                .fill(Color.black.opacity(0.58))
                .frame(width: max(0, frameRect.minX), height: frameRect.height)
                .position(x: max(0, frameRect.minX) / 2, y: frameRect.midY)

            Rectangle()
                .fill(Color.black.opacity(0.58))
                .frame(width: max(0, size.width - frameRect.maxX), height: frameRect.height)
                .position(x: frameRect.maxX + max(0, size.width - frameRect.maxX) / 2, y: frameRect.midY)
        }
    }
}
