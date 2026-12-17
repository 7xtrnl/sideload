import Foundation
import SideSign

/// Creates Apple "anisette" headers on the device (needed for Apple sign-in).
/// Uses SideSign's on-device anisette (ODA) support. The identifier and the
/// provisioning blob are kept in the Keychain so they survive app restarts.
actor AnisetteService {
    static let shared = AnisetteService()

    private let manager = AnisetteDataManager(baseDirectory: AppPaths.anisetteDir)
    private let metadataURL = URL(string: "https://servers.sidestore.io/servers.json")!
    private let fallbackURL = URL(string: "https://zzz.haus/oda.json")!

    private func deviceIdentifier() -> UUID {
        if let stored = KeychainStore.string(for: "anisette-id"), let uuid = UUID(uuidString: stored) {
            return uuid
        }
        let uuid = UUID()
        KeychainStore.setString(uuid.uuidString, for: "anisette-id")
        return uuid
    }

    func fetch() async throws -> AnisetteData {
        let identifier = deviceIdentifier()
        let existingBlob = KeychainStore.data(for: "anisette-adi")
        do {
            let result = try await manager.fetchAnisetteData(
                mode: .remoteODA(sourceURL: metadataURL, fallbackURL: fallbackURL),
                identifier: identifier,
                existingAdiBlob: existingBlob
            )
            if let newBlob = result.newAdiBlob {
                KeychainStore.set(newBlob, for: "anisette-adi")
            }
            return result.data
        } catch {
            throw HubError.message("Could not get Apple sign-in data. Check your internet connection and try again. (\(error.localizedDescription))")
        }
    }
}
