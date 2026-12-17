import Foundation
import SideSign
import AnisetteKit

/// Creates Apple "anisette" headers on the device (needed for Apple sign-in).
///
/// Since November 2026 Apple rejects on-device anisette (ODA) provisioning with
/// HTTP 401 at its PTM/TK step. Apple's sign-in edge also answers HTTP 503 when
/// the client info says "macOS;" instead of "Mac OS X;", and it rejects the old
/// macOS 10.12 identity with error -22410. LocalHub therefore uses Mac-based v3
/// anisette servers (the same servers as the PC Local Sideloader), sends the
/// current "Mac OS X;26.6;25F84" identity, and keeps the provisioned identity
/// (adi.pb) in the Keychain so it survives app restarts.
actor AnisetteService {
    static let shared = AnisetteService()

    private let manager = AnisetteDataManager(baseDirectory: AppPaths.anisetteDir)

    /// Mac-based v3 servers, tried in order. Android-ADI servers fail Apple's
    /// provisioning check.
    static let servers: [URL] = [
        "https://mac-ani.jkcoxson.com",
        "https://new.ani.sidestore.io",
        "https://ani3.stikstore.app",
    ].compactMap { URL(string: $0) }

    /// Used when a server does not report its own identity.
    static let fallbackClientInfo = "<MacBookPro13,3> <Mac OS X;26.6;25F84> <com.apple.AuthKit/1 (com.apple.akd/1.0)>"
    static let fallbackUserAgent = "akd/1.0 CFNetwork/811.5.4 Darwin/16.7.0"

    private struct ServerIdentity: Decodable {
        let clientInfo: String
        let userAgent: String

        enum CodingKeys: String, CodingKey {
            case clientInfo = "client_info"
            case userAgent = "user_agent"
        }
    }

    private struct Identity {
        let clientInfo: String
        let userAgent: String
    }

    // MARK: State

    private func deviceIdentifier(rotate: Bool = false) -> UUID {
        if !rotate, let stored = KeychainStore.string(for: "anisette-id"), let uuid = UUID(uuidString: stored) {
            return uuid
        }
        let uuid = UUID()
        KeychainStore.setString(uuid.uuidString, for: "anisette-id")
        return uuid
    }

    // MARK: Fetch

    func fetch() async throws -> AnisetteData {
        var firstFailure: String?
        for server in Self.servers {
            let identity = await serverIdentity(from: server)
                ?? Identity(clientInfo: Self.fallbackClientInfo, userAgent: Self.fallbackUserAgent)
            do {
                return try await fetch(from: server, identity: identity)
            } catch {
                if firstFailure == nil {
                    firstFailure = "\(server.host ?? server.absoluteString): \(Self.brief(error))"
                }
            }
        }
        let detail = firstFailure.map { " Last error: \($0)" } ?? ""
        throw HubError.message("Could not get Apple sign-in data. Check your internet connection and try again.\(detail)")
    }

    private func fetch(from server: URL, identity: Identity) async throws -> AnisetteData {
        let identifier = deviceIdentifier()
        let storedBlob = KeychainStore.data(for: "anisette-adi")
        do {
            return try await requestAnisette(from: server, identity: identity, identifier: identifier, blob: storedBlob)
        } catch {
            // A stored identity can be refused (for example after an update to
            // the anisette service). Drop it and provision a fresh one once.
            // Keep it when the network is simply down.
            guard storedBlob != nil, !(error is URLError) else { throw error }
            KeychainStore.delete("anisette-adi")
            let freshIdentifier = deviceIdentifier(rotate: true)
            return try await requestAnisette(from: server, identity: identity, identifier: freshIdentifier, blob: nil)
        }
    }

    private func requestAnisette(from server: URL, identity: Identity, identifier: UUID, blob: Data?) async throws -> AnisetteData {
        let headers = AnisetteRequestHeaders().with {
            $0.clientInfo = identity.clientInfo
            $0.userAgent = identity.userAgent
        }
        let result = try await manager.fetchAnisetteData(
            mode: .remote(server: server),
            identifier: identifier,
            existingAdiBlob: blob,
            headers: headers
        )
        if let newBlob = result.newAdiBlob {
            KeychainStore.set(newBlob, for: "anisette-adi")
        }
        return result.data
    }

    // MARK: Server identity

    /// Asks the anisette server which client info and user agent it expects.
    /// The servers report an old macOS version (10.12.6) that Apple now rejects
    /// with -22410, so LocalHub updates it to a current macOS version.
    private func serverIdentity(from server: URL) async -> Identity? {
        let base = server.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(base)/v3/client_info") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("LocalHub/1.0", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
              let decoded = try? JSONDecoder().decode(ServerIdentity.self, from: data) else { return nil }
        let clientInfo = Self.modernClientInfo(decoded.clientInfo)
        let userAgent = decoded.userAgent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isUsableClientInfo(clientInfo), !userAgent.isEmpty else { return nil }
        return Identity(clientInfo: clientInfo, userAgent: userAgent)
    }

    static func modernClientInfo(_ raw: String) -> String {
        let fixed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "<macOS;", with: "<Mac OS X;")
        // <model> <OS;version;build> <client>
        let parts = fixed.components(separatedBy: "> <")
        guard parts.count == 3 else { return fixed }
        let fields = parts[1].components(separatedBy: ";")
        let major = fields.count >= 2 ? Int(fields[1].components(separatedBy: ".").first ?? "") : nil
        if fields.first == "Mac OS X", let major, major < 13 {
            // macOS 10.12.6 and other old identities get error -22410 from Apple.
            return parts[0] + "> <Mac OS X;26.6;25F84> <" + parts[2]
        }
        return fixed
    }

    static func isUsableClientInfo(_ value: String) -> Bool {
        value.hasPrefix("<")
            && value.contains("<Mac OS X;")
            && !value.contains("macOS;")
            && value.filter { $0 == "<" }.count == 3
    }

    private static func brief(_ error: Error) -> String {
        let text = error.localizedDescription
        return text.count > 120 ? String(text.prefix(120)) + "…" : text
    }
}
