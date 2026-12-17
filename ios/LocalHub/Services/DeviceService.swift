import Foundation
import UIKit
import Minimuxer

/// Thread-safe holder for the tunnel values that minimuxer reports back.
final class ConnectionStateBox: @unchecked Sendable {
    private let lock = NSLock()
    private var _tunnelIfaceIp: String?
    private var _tunnelPeerIp: String?
    private var _tunnelPeerSubnetMask: String?
    private var _tunnelPeerReachable = false
    private var _tunnelIfaceSubnetMask: String?
    private var _remoteReachable = false
    private var _overrideTunnelPeerReachable = false

    var tunnelIfaceIp: String? {
        get { lock.lock(); defer { lock.unlock() }; return _tunnelIfaceIp }
        set { lock.lock(); _tunnelIfaceIp = newValue; lock.unlock() }
    }

    var tunnelPeerIp: String? {
        get { lock.lock(); defer { lock.unlock() }; return _tunnelPeerIp }
        set { lock.lock(); _tunnelPeerIp = newValue; lock.unlock() }
    }

    var tunnelPeerSubnetMask: String? {
        get { lock.lock(); defer { lock.unlock() }; return _tunnelPeerSubnetMask }
        set { lock.lock(); _tunnelPeerSubnetMask = newValue; lock.unlock() }
    }

    var tunnelPeerReachable: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _tunnelPeerReachable }
        set { lock.lock(); _tunnelPeerReachable = newValue; lock.unlock() }
    }

    var tunnelIfaceSubnetMask: String? {
        get { lock.lock(); defer { lock.unlock() }; return _tunnelIfaceSubnetMask }
        set { lock.lock(); _tunnelIfaceSubnetMask = newValue; lock.unlock() }
    }

    var remoteReachable: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _remoteReachable }
        set { lock.lock(); _remoteReachable = newValue; lock.unlock() }
    }

    var overrideTunnelPeerReachable: Bool {
        get { lock.lock(); defer { lock.unlock() }; return _overrideTunnelPeerReachable }
        set { lock.lock(); _overrideTunnelPeerReachable = newValue; lock.unlock() }
    }

    var overrideTunnelPeerIp: String {
        get { UserDefaults.standard.string(forKey: "overrideTunnelPeerIp") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "overrideTunnelPeerIp") }
    }

    var summary: String {
        lock.lock()
        defer { lock.unlock() }
        let iface = _tunnelIfaceIp ?? "—"
        let peer = _tunnelPeerIp ?? "—"
        return "Tunnel \(iface) → peer \(peer)"
    }
}

/// Talks to minimuxer: pairing file, local VPN connection, app install/remove.
final class DeviceService: @unchecked Sendable {
    static let shared = DeviceService()

    private let minimuxer = Minimuxer.shared
    private let box = ConnectionStateBox()
    private let lock = NSLock()
    private var didStart = false
    private var emproxyStarted = false
    private var emproxyError: String?
    private let mountPath = AppPaths.documents.absoluteString

    private init() {}

    var hasPairingFile: Bool {
        FileManager.default.fileExists(atPath: AppPaths.pairingFile.path)
    }

    var isVPNInterfacePresent: Bool { minimuxer.network.isUTunAvailable }
    var connectionSummary: String { box.summary }

    var wireGuardServerRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return emproxyStarted
    }

    var wireGuardServerError: String? {
        lock.lock()
        defer { lock.unlock() }
        return emproxyError
    }

    var overridePeerIP: String {
        get { box.overrideTunnelPeerIp }
        set { box.overrideTunnelPeerIp = newValue }
    }

    func pairingContent() -> String? {
        guard let data = try? Data(contentsOf: AppPaths.pairingFile) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: Pairing file

    func importPairing(from url: URL) throws {
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        let data = try Data(contentsOf: url)
        guard let raw = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let plist = raw as? [String: Any] else {
            throw HubError.pairing("This is not a valid pairing file (property list).")
        }
        try DeviceService.validatePairing(plist)
        let xml = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
        try xml.write(to: AppPaths.pairingFile, options: .atomic)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: AppPaths.pairingFile.path)
    }

    static func validatePairing(_ plist: [String: Any]) throws {
        let rpKeys = ["private_key", "public_key", "identifier"]
        let lockdownKeys = [
            "UDID", "HostID", "HostCertificate", "HostPrivateKey",
            "RootCertificate", "RootPrivateKey", "DeviceCertificate",
            "EscrowBag", "SystemBUID", "WiFiMACAddress"
        ]
        let isRP = rpKeys.allSatisfy { plist[$0] != nil }
        let isLockdown = lockdownKeys.allSatisfy { plist[$0] != nil }
        if isRP && isLockdown {
            throw HubError.pairing("This pairing file has both formats. Use a pairing file from the Local Sideloader on your PC.")
        }
        guard isRP || isLockdown else {
            throw HubError.pairing("This pairing file is missing required keys. Use a pairing file from the Local Sideloader on your PC.")
        }
    }

    // MARK: Connection

    private func bindConnection() async {
        let box = self.box
        let binding = ConnectionConfigBinding(
            setTunnelIfaceIp: { box.tunnelIfaceIp = $0 },
            setTunnelPeerIp: { box.tunnelPeerIp = $0 },
            setTunnelPeerSubnetMask: { box.tunnelPeerSubnetMask = $0 },
            setTunnelPeerReachable: { box.tunnelPeerReachable = $0 },
            setTunnelIfaceSubnetMask: { box.tunnelIfaceSubnetMask = $0 },
            getRemoteServerIp: { "" },
            setRemoteReachable: { box.remoteReachable = $0 },
            getOverrideTunnelPeerIp: { box.overrideTunnelPeerIp },
            setOverrideTunnelPeerReachable: { box.overrideTunnelPeerReachable = $0 },
            getConnectionMode: { .localVPN }
        )
        await minimuxer.core.bindConnectionConfig(binding)
    }

    private func ensureStarted() async throws {
        guard let content = pairingContent(), !content.isEmpty else {
            throw HubError.pairingMissing
        }
        lock.lock()
        let already = didStart
        lock.unlock()
        if already { return }
        await bindConnection()
        await startWireGuardServerIfNeeded()
        do {
            try await minimuxer.core.start(pairingFile: content, mountPath: mountPath)
            lock.lock()
            didStart = true
            lock.unlock()
        } catch {
            throw HubError.device(DeviceService.describe(error))
        }
    }

    /// Starts minimuxer's EMProxy server so the WireGuard app (SideStore.conf) can
    /// reach the device through the loopback tunnel. It is harmless when LocalDevVPN
    /// is used instead. A failure is kept for the UI and does not block LocalDevVPN.
    private func startWireGuardServerIfNeeded() async {
        lock.lock()
        let already = emproxyStarted
        lock.unlock()
        if already { return }

        let override = box.overrideTunnelPeerIp.trimmingCharacters(in: .whitespacesAndNewlines)
        let discovered = (box.tunnelPeerIp ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let peer = !override.isEmpty ? override : (!discovered.isEmpty ? discovered : "10.7.0.1")
        // Without a VPN tunnel there is nothing to wake yet. The server still binds and
        // answers WireGuard handshakes as soon as the tunnel is turned on.
        let vpnPresent = minimuxer.network.isUTunAvailable
        minimuxer.emproxy.setHandshakeClient(host: peer, port: MinimuxerConstants.lockdowndPort, enabled: vpnPresent && !peer.isEmpty)
        do {
            try await minimuxer.emproxy.start(host: MinimuxerConstants.empServerHost, port: MinimuxerConstants.empServerPort)
            lock.lock()
            emproxyStarted = true
            emproxyError = nil
            lock.unlock()
        } catch {
            lock.lock()
            emproxyError = error.localizedDescription
            lock.unlock()
        }
    }

    struct ReadyResult {
        var ready: Bool
        var udid: String?
        var vpnPresent: Bool
        var errorText: String?
    }

    func checkReady() async -> ReadyResult {
        let vpn = minimuxer.network.isUTunAvailable
        guard hasPairingFile else {
            return ReadyResult(ready: false, udid: nil, vpnPresent: vpn, errorText: "No pairing file yet. Import a pairing file first.")
        }
        do {
            try await ensureStarted()
        } catch {
            return ReadyResult(ready: false, udid: nil, vpnPresent: vpn, errorText: error.localizedDescription)
        }
        // Re-scan the tunnel peer now that the VPN and the WireGuard server are up.
        await minimuxer.network.refreshEndpoint()
        let result = await minimuxer.core.isReady(withNetworkCheck: false, withDDIMountCheck: false)
        switch result {
        case .failure(let error):
            return ReadyResult(ready: false, udid: nil, vpnPresent: minimuxer.network.isUTunAvailable, errorText: DeviceService.describe(error))
        case .success:
            do {
                let udid = try await minimuxer.core.fetchUDID()
                return ReadyResult(ready: true, udid: udid, vpnPresent: minimuxer.network.isUTunAvailable, errorText: nil)
            } catch {
                return ReadyResult(ready: false, udid: nil, vpnPresent: minimuxer.network.isUTunAvailable, errorText: DeviceService.describe(error))
            }
        }
    }

    static func describe(_ error: Error) -> String {
        guard let error = error as? MinimuxerError else { return error.localizedDescription }
        switch error {
        case .noVPN:
            return "No VPN tunnel is connected. Turn on LocalDevVPN (if installed) or WireGuard with the SideStore config, then tap Check connection."
        case .invalidVPN(let reason):
            return "VPN tunnel problem. \(reason)"
        case .noConnection:
            return "No network connection."
        case .pairingNotLoaded(let reason):
            return "Pairing file is not loaded. \(reason)"
        case .notStarted:
            return "Device connection is not started."
        case .invalidPairing(_, let reason):
            return "Invalid pairing file. \(reason)"
        case .noDevice(let reason), .notReachable(let reason):
            return "Device not reachable. \(reason)"
        case .connectionModeNotConfigured:
            return "Connection mode is not configured."
        default:
            return error.description
        }
    }

    // MARK: Device operations

    func fetchUDID() async throws -> String {
        do {
            return try await minimuxer.core.fetchUDID()
        } catch {
            throw HubError.device(DeviceService.describe(error))
        }
    }

    func sendAppBundle(bundleID: String, appURL: URL) async throws {
        do {
            try await minimuxer.core.sendAppBundleAfc(bundleId: bundleID, appURL: appURL)
        } catch {
            throw HubError.device(DeviceService.describe(error))
        }
    }

    func installAppBundle(bundleID: String, appName: String) async throws {
        do {
            try await minimuxer.core.installAppBundle(bundleId: bundleID, appName: appName)
        } catch {
            throw HubError.device(DeviceService.describe(error))
        }
    }

    func removeApp(bundleID: String) async throws {
        do {
            try await minimuxer.core.removeApp(bundleId: bundleID)
        } catch {
            throw HubError.device(DeviceService.describe(error))
        }
    }

    func shutdown() async {
        _ = try? await minimuxer.core.stop()
        lock.lock()
        let hadProxy = emproxyStarted
        emproxyStarted = false
        emproxyError = nil
        didStart = false
        lock.unlock()
        if hadProxy {
            _ = try? await minimuxer.emproxy.stop()
        }
    }
}
