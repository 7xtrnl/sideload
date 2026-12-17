import Foundation

enum SourceService {
    static func fetchDocument(from url: URL) async throws -> SourceDocument {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("LocalHub/0.1 (iOS)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
            throw HubError.message("The source returned HTTP \(http.statusCode).")
        }
        do {
            return try JSONDecoder().decode(SourceDocument.self, from: data)
        } catch {
            throw HubError.message("This URL is not a valid app source (JSON).")
        }
    }
}
