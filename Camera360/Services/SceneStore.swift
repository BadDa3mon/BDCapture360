import Foundation
import UIKit

final class SceneStore {
    enum StoreError: Error {
        case cannotCreateDirectory
        case imageWriteFailed
        case zipBuildFailed
    }

    private let fm = FileManager.default

    struct SavedSceneSummary: Identifiable {
        let scene: SceneRecord
        let capturedCount: Int
        let totalCount: Int
        let isComplete: Bool

        var id: UUID { scene.id }
    }

    private var scenesRootURL: URL {
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base.appendingPathComponent("scenes", isDirectory: true)
    }

    func createScene(name: String, grid: CaptureGridConfig, constants: CaptureConstants) throws -> SceneRecord {
        let scene = SceneRecord(id: UUID(), name: name, createdAtUTC: Date(), grid: grid, constants: constants)
        try createDirectories(for: scene.id)
        try persistSceneRecord(scene)
        return scene
    }

    func sceneDirectory(for sceneID: UUID) -> URL {
        scenesRootURL.appendingPathComponent(sceneID.uuidString, isDirectory: true)
    }

    func imagesDirectory(for sceneID: UUID) -> URL {
        sceneDirectory(for: sceneID).appendingPathComponent("images", isDirectory: true)
    }

    func manifestURL(for sceneID: UUID) -> URL {
        sceneDirectory(for: sceneID).appendingPathComponent("manifest.json")
    }

    func saveFrameData(_ data: Data, sceneID: UUID, targetIndex: Int) throws -> String {
        let fileName = String(format: "img_%04d.jpg", targetIndex + 1)
        let url = imagesDirectory(for: sceneID).appendingPathComponent(fileName)
        do {
            try data.write(to: url, options: .atomic)
            return "images/\(fileName)"
        } catch {
            throw StoreError.imageWriteFailed
        }
    }

    func writeManifest(scene: SceneRecord, frames: [CapturedFrame]) throws {
        let manifest = SceneManifest(
            sceneID: scene.id,
            device: .init(
                model: UIDevice.current.model,
                iosVersion: UIDevice.current.systemVersion,
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
            ),
            capture: .init(
                timestampUTC: scene.createdAtUTC,
                grid: scene.grid,
                constants: scene.constants
            ),
            images: frames.sorted { $0.targetIndex < $1.targetIndex }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(manifest)
        try data.write(to: manifestURL(for: scene.id), options: .atomic)
    }

    func loadManifest(sceneID: UUID) throws -> SceneManifest {
        let data = try Data(contentsOf: manifestURL(for: sceneID))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SceneManifest.self, from: data)
    }

    func loadSceneRecord(sceneID: UUID) throws -> SceneRecord {
        let url = sceneDirectory(for: sceneID).appendingPathComponent("scene.json")
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(SceneRecord.self, from: data)
    }

    func listSavedScenes() -> [SavedSceneSummary] {
        let root = scenesRootURL
        guard let dirs = try? fm.contentsOfDirectory(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var result: [SavedSceneSummary] = []
        for dir in dirs {
            guard (try? dir.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true else { continue }
            let sceneURL = dir.appendingPathComponent("scene.json")
            guard
                let sceneData = try? Data(contentsOf: sceneURL),
                let scene = try? JSONDecoder.withISO8601.decode(SceneRecord.self, from: sceneData)
            else { continue }

            let manifest = try? loadManifest(sceneID: scene.id)
            let capturedCount = manifest?.images.count ?? allImageURLs(sceneID: scene.id).count
            let total = scene.grid.targets.count
            result.append(
                SavedSceneSummary(
                    scene: scene,
                    capturedCount: min(capturedCount, total),
                    totalCount: total,
                    isComplete: capturedCount >= total
                )
            )
        }

        return result.sorted { $0.scene.createdAtUTC > $1.scene.createdAtUTC }
    }

    func allImageURLs(sceneID: UUID) -> [URL] {
        let dir = imagesDirectory(for: sceneID)
        let files = (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        return files.sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    func buildPayloadZip(sceneID: UUID) throws -> URL {
        let manifest = try normalizedManifestForUpload(sceneID: sceneID)
        let images = allImageURLs(sceneID: sceneID)
        guard fm.fileExists(atPath: manifest.path), !images.isEmpty else {
            throw StoreError.zipBuildFailed
        }

        let zipDir = sceneDirectory(for: sceneID).appendingPathComponent("zip", isDirectory: true)
        try fm.createDirectory(at: zipDir, withIntermediateDirectories: true)
        let zipURL = zipDir.appendingPathComponent("payload.zip")

        var entries: [ZipArchiveBuilder.Entry] = [ZipArchiveBuilder.Entry(sourceURL: manifest, zipPath: "manifest.json")]
        entries.append(contentsOf: images.map { ZipArchiveBuilder.Entry(sourceURL: $0, zipPath: "images/\($0.lastPathComponent)") })

        do {
            try ZipArchiveBuilder.createArchive(at: zipURL, entries: entries)
            return zipURL
        } catch {
            throw StoreError.zipBuildFailed
        }
    }

    private func normalizedManifestForUpload(sceneID: UUID) throws -> URL {
        let sourceURL = manifestURL(for: sceneID)
        guard let manifest = try? loadManifest(sceneID: sceneID) else { return sourceURL }

        let normalizedURL = sceneDirectory(for: sceneID)
            .appendingPathComponent("zip", isDirectory: true)
            .appendingPathComponent("manifest_upload.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(manifest)
        try data.write(to: normalizedURL, options: .atomic)
        return normalizedURL
    }

    private func createDirectories(for sceneID: UUID) throws {
        let root = sceneDirectory(for: sceneID)
        let images = root.appendingPathComponent("images", isDirectory: true)
        let zip = root.appendingPathComponent("zip", isDirectory: true)
        do {
            try fm.createDirectory(at: scenesRootURL, withIntermediateDirectories: true)
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            try fm.createDirectory(at: images, withIntermediateDirectories: true)
            try fm.createDirectory(at: zip, withIntermediateDirectories: true)
        } catch {
            throw StoreError.cannotCreateDirectory
        }
    }

    private func persistSceneRecord(_ scene: SceneRecord) throws {
        let url = sceneDirectory(for: scene.id).appendingPathComponent("scene.json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(scene).write(to: url, options: .atomic)
    }
}

private extension JSONDecoder {
    static var withISO8601: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
