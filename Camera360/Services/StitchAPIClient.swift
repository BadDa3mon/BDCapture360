import Foundation

final class StitchAPIClient {
    var baseURL: URL

    init(baseURL: URL = URL(string: "https://example.com")!) {
        self.baseURL = baseURL
    }

    func uploadScene(sceneID: UUID, sceneStore: SceneStore) async throws -> String {
        let zipURL = try sceneStore.buildPayloadZip(sceneID: sceneID)

        var request = URLRequest(url: baseURL.appendingPathComponent("/api/pano/stitch"))
        request.httpMethod = "POST"
        request.setValue("application/zip", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: zipURL.path),
           let fileSize = attrs[.size] as? NSNumber {
            request.setValue(fileSize.stringValue, forHTTPHeaderField: "Content-Length")
        }

        let (data, response) = try await URLSession.shared.upload(for: request, fromFile: zipURL)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let decoded = try JSONDecoder().decode(StitchJobResponse.self, from: data)
        return decoded.jobID
    }

    func getJobStatus(jobID: String) async throws -> StitchJobStatus {
        let url = baseURL.appendingPathComponent("/api/pano/stitch/\(jobID)")
        let (data, response) = try await URLSession.shared.data(from: url)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(StitchJobStatus.self, from: data)
    }
}
