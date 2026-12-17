import Foundation

/// WireGuard tunnel that SideStore's loopback server (EMProxy, inside minimuxer) answers.
/// This is the same config file and keys that SideStore ships as SideStore.conf.
enum WireGuardConfig {
    static let fileName = "SideStore.conf"

    static let content = """
    [Interface]
    PrivateKey = AIIeeUDvk3NeAFJ9BWCQvPJize/9WZibMnGJ/0rt5k4=
    Address = 10.7.0.10/24

    [Peer]
    PublicKey = kHDoekeYhBvfW9a9UQ+UCmpbG423eejTjcjW+DT+JF0=
    AllowedIPs = 10.7.0.1/32
    Endpoint = 127.0.0.1:51820
    PersistentKeepalive = 25

    """

    /// Writes SideStore.conf into the Documents folder (Files > On My iPad > LocalHub).
    @discardableResult
    static func exportToDocuments() -> URL? {
        let url = AppPaths.documents.appendingPathComponent(fileName)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }
}
