import Foundation

struct CaptureGridConfig: Codable, Equatable {
    var yawStepDeg: Double = 30
    var pitchesDeg: [Double] = [0, 35, -35]
    var zenithDeg: Double = 80
    var nadirDeg: Double = -80
    var includeZenithNadir: Bool = true

    enum CodingKeys: String, CodingKey {
        case yawStepDeg = "yaw_step_deg"
        case pitchesDeg = "pitches_deg"
        case zenithDeg = "zenith_deg"
        case nadirDeg = "nadir_deg"
        case includeZenithNadir = "include_zenith_nadir"
    }

    enum LegacyCodingKeys: String, CodingKey {
        case yawStepDeg
        case pitchesDeg
        case zenithDeg
        case nadirDeg
        case includeZenithNadir
    }

    init(
        yawStepDeg: Double = 30,
        pitchesDeg: [Double] = [0, 35, -35],
        zenithDeg: Double = 80,
        nadirDeg: Double = -80,
        includeZenithNadir: Bool = true
    ) {
        self.yawStepDeg = yawStepDeg
        self.pitchesDeg = pitchesDeg
        self.zenithDeg = zenithDeg
        self.nadirDeg = nadirDeg
        self.includeZenithNadir = includeZenithNadir
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)

        yawStepDeg =
            (try? container.decode(Double.self, forKey: .yawStepDeg)) ??
            (try? legacy.decode(Double.self, forKey: .yawStepDeg)) ?? 30
        pitchesDeg =
            (try? container.decode([Double].self, forKey: .pitchesDeg)) ??
            (try? legacy.decode([Double].self, forKey: .pitchesDeg)) ?? [0, 35, -35]
        zenithDeg =
            (try? container.decode(Double.self, forKey: .zenithDeg)) ??
            (try? legacy.decode(Double.self, forKey: .zenithDeg)) ?? 80
        nadirDeg =
            (try? container.decode(Double.self, forKey: .nadirDeg)) ??
            (try? legacy.decode(Double.self, forKey: .nadirDeg)) ?? -80
        includeZenithNadir =
            (try? container.decode(Bool.self, forKey: .includeZenithNadir)) ??
            (try? legacy.decode(Bool.self, forKey: .includeZenithNadir)) ?? true
    }

    var targets: [CaptureTarget] {
        var result: [CaptureTarget] = []
        for pitch in pitchesDeg {
            var yaw: Double = 0
            while yaw < 360 {
                result.append(CaptureTarget(yawDeg: yaw, pitchDeg: pitch, label: "\(Int(yaw))° / \(Int(pitch))°"))
                yaw += yawStepDeg
            }
        }
        if includeZenithNadir {
            result.append(CaptureTarget(yawDeg: 0, pitchDeg: zenithDeg, label: "Zenith"))
            result.append(CaptureTarget(yawDeg: 0, pitchDeg: nadirDeg, label: "Nadir"))
        }
        return result
    }
}

struct CaptureConstants: Codable, Equatable {
    var thresholdDeg: Double = 2.6
    var greenZoneDeg: Double = 1.8
    var dwellMs: Int = 200
    var cooldownMs: Int = 600
    var maxAngularVelocityDeg: Double = 75
    var jpegQuality: Double = 0.9
    var autoCaptureEnabled: Bool = true
    var autoLockAEAF: Bool = false
}

struct CaptureTarget: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    let yawDeg: Double
    let pitchDeg: Double
    let label: String
}

struct MotionSample: Equatable {
    let yawDeg: Double
    let pitchDeg: Double
    let rollDeg: Double
    let angularVelocityDeg: Double
    let timestamp: Date
}

struct CapturedFrame: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    let targetIndex: Int
    let file: String
    let yawDeg: Double
    let pitchDeg: Double
    let rollDeg: Double
    let timestampUTC: Date
    let exposureLocked: Bool
    let focusLocked: Bool

    enum CodingKeys: String, CodingKey {
        case targetIndex = "target_index"
        case file
        case yawDeg = "yaw_deg"
        case pitchDeg = "pitch_deg"
        case rollDeg = "roll_deg"
        case timestampUTC = "timestamp_utc"
        case exposureLocked = "exposure_locked"
        case focusLocked = "focus_locked"
    }

    enum LegacyCodingKeys: String, CodingKey {
        case targetIndex
        case file
        case yawDeg
        case pitchDeg
        case rollDeg
        case timestampUTC
        case exposureLocked
        case focusLocked
    }

    init(
        id: UUID = UUID(),
        targetIndex: Int,
        file: String,
        yawDeg: Double,
        pitchDeg: Double,
        rollDeg: Double,
        timestampUTC: Date,
        exposureLocked: Bool,
        focusLocked: Bool
    ) {
        self.id = id
        self.targetIndex = targetIndex
        self.file = file
        self.yawDeg = yawDeg
        self.pitchDeg = pitchDeg
        self.rollDeg = rollDeg
        self.timestampUTC = timestampUTC
        self.exposureLocked = exposureLocked
        self.focusLocked = focusLocked
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)

        id = UUID()
        targetIndex =
            (try? container.decode(Int.self, forKey: .targetIndex)) ??
            (try? legacy.decode(Int.self, forKey: .targetIndex)) ?? 0
        file =
            (try? container.decode(String.self, forKey: .file)) ??
            (try? legacy.decode(String.self, forKey: .file)) ?? ""
        yawDeg =
            (try? container.decode(Double.self, forKey: .yawDeg)) ??
            (try? legacy.decode(Double.self, forKey: .yawDeg)) ?? 0
        pitchDeg =
            (try? container.decode(Double.self, forKey: .pitchDeg)) ??
            (try? legacy.decode(Double.self, forKey: .pitchDeg)) ?? 0
        rollDeg =
            (try? container.decode(Double.self, forKey: .rollDeg)) ??
            (try? legacy.decode(Double.self, forKey: .rollDeg)) ?? 0
        timestampUTC =
            (try? container.decode(Date.self, forKey: .timestampUTC)) ??
            (try? legacy.decode(Date.self, forKey: .timestampUTC)) ?? Date()
        exposureLocked =
            (try? container.decode(Bool.self, forKey: .exposureLocked)) ??
            (try? legacy.decode(Bool.self, forKey: .exposureLocked)) ?? false
        focusLocked =
            (try? container.decode(Bool.self, forKey: .focusLocked)) ??
            (try? legacy.decode(Bool.self, forKey: .focusLocked)) ?? false
    }
}

struct SceneRecord: Identifiable, Codable {
    let id: UUID
    let name: String
    let createdAtUTC: Date
    let grid: CaptureGridConfig
    let constants: CaptureConstants
}

struct SceneManifest: Codable {
    struct Device: Codable {
        let model: String
        let iosVersion: String
        let appVersion: String

        enum CodingKeys: String, CodingKey {
            case model
            case iosVersion = "ios_version"
            case appVersion = "app_version"
        }

        enum LegacyCodingKeys: String, CodingKey {
            case model
            case iosVersion
            case appVersion
        }

        init(model: String, iosVersion: String, appVersion: String) {
            self.model = model
            self.iosVersion = iosVersion
            self.appVersion = appVersion
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
            model = (try? container.decode(String.self, forKey: .model)) ??
                (try? legacy.decode(String.self, forKey: .model)) ?? "iPhone"
            iosVersion = (try? container.decode(String.self, forKey: .iosVersion)) ??
                (try? legacy.decode(String.self, forKey: .iosVersion)) ?? "unknown"
            appVersion = (try? container.decode(String.self, forKey: .appVersion)) ??
                (try? legacy.decode(String.self, forKey: .appVersion)) ?? "1.0"
        }
    }

    struct CaptureInfo: Codable {
        let timestampUTC: Date
        let grid: CaptureGridConfig
        let constants: CaptureConstants

        enum CodingKeys: String, CodingKey {
            case timestampUTC = "timestamp_utc"
            case grid
            case constants
        }
    }

    let sceneID: UUID
    let device: Device
    let capture: CaptureInfo
    let images: [CapturedFrame]

    enum CodingKeys: String, CodingKey {
        case sceneID = "scene_id"
        case device
        case capture
        case images
    }
}

struct StitchJobResponse: Codable {
    let jobID: String

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
    }
}

struct StitchJobStatus: Codable {
    let jobID: String
    let status: String
    let progress: Double?
    let message: String?
    let resultURL: URL?
    let previewURL: URL?
    let width: Int?
    let height: Int?

    enum CodingKeys: String, CodingKey {
        case jobID = "job_id"
        case status
        case progress
        case message
        case resultURL = "result_url"
        case previewURL = "preview_url"
        case width
        case height
    }
}
