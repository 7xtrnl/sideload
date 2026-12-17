import Foundation
import SwiftUI
import UIKit
import SideSign

/// Main app state: Apple sign-in, certificates, device connection, app library, sources.
@MainActor
final class HubModel: ObservableObject {
    static let shared = HubModel()
    static let xcodeVersion = "26.0 (26A242)"

    // MARK: Published state

    @Published var account: Account?
    @Published var session: Session?
    @Published var teams: [Team] = []
    @Published var selectedTeamID: String?
    @Published var certificate: CertificateSummary?
    @Published var portalCertificates: [PortalCertificate] = []
    @Published var apps: [AppRecord] = []
    @Published var sources: [AppSource] = []
    @Published var sourceDocuments: [String: SourceDocument] = [:]
    @Published var deviceStatus = DeviceStatus()
    @Published var hasPairingFile = false
    @Published var busyTitle: String?
    @Published var isCheckingDevice = false
    @Published var isLoadingCertificates = false
    @Published var notice: Notice?
    @Published var twoFactorPrompt: TwoFactorPrompt?
    @Published var logs: [LogLine] = []
    @Published var autoRefreshEnabled = true
    @Published var appearance: AppAppearance = .system

    // MARK: Private state

    private var twoFactorContinuation: CheckedContinuation<TwoFactorResponse, Error>?
    private var certificateCache: [String: X509Certificate] = [:]

    private init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: "autoRefreshEnabled") != nil {
            autoRefreshEnabled = defaults.bool(forKey: "autoRefreshEnabled")
        } else {
            autoRefreshEnabled = true
        }
        appearance = AppAppearance(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system
    }

    // MARK: Computed

    var isSignedIn: Bool { account != nil && session != nil }
    var selectedTeam: Team? { teams.first(where: { $0.identifier == selectedTeamID }) }
    var isBusy: Bool { busyTitle != nil }
    var isSetupComplete: Bool { hasPairingFile && isSignedIn && certificate != nil }

    var nextExpiryText: String {
        let dates = apps.compactMap { $0.expiresAt }
        guard let next = dates.min() else { return "No apps installed yet." }
        return Self.expiryText(next)
    }

    // MARK: Bootstrap

    func bootstrap() {
        WireGuardConfig.exportToDocuments()
        hasPairingFile = DeviceService.shared.hasPairingFile
        loadLibrary()
        loadSources()
        loadStoredAuth()
        if hasPairingFile {
            Task { await refreshDeviceStatus() }
        }
        BackgroundRefreshManager.schedule()
    }

    // MARK: Logging / notices

    func log(_ text: String) {
        let line = LogLine(date: Date(), text: text)
        logs.append(line)
        if logs.count > 300 {
            logs.removeFirst(logs.count - 300)
        }
    }

    func clearLogs() {
        logs = []
    }

    func presentError(_ error: Error, title: String) {
        let message = Self.friendlyMessage(for: error)
        log("\(title): \(message)")
        notice = Notice(kind: .error, title: title, message: message)
    }

    static func friendlyMessage(for error: Error) -> String {
        if let hub = error as? HubError {
            return hub.errorDescription ?? "Unknown error."
        }
        if let portal = error as? DeveloperPortalError {
            switch portal {
            case .incorrectCredentials:
                return "Wrong Apple ID or password."
            case .incorrectVerificationCode:
                return "The verification code is wrong. Try again."
            case .tooManyCertificates:
                return "Apple says this team already has the maximum number of certificates. Revoke an old certificate in the Certificates tab, then try again."
            case .requiresTwoFactorAuthentication:
                return "Apple requires two-factor authentication for this account."
            case .appSpecificPasswordRequired:
                return "This Apple ID needs an app-specific password. Create one at account.apple.com and use it as the password."
            case .noTeams:
                return "This Apple ID has no development team."
            case .userCancelled:
                return "Sign-in was cancelled."
            case .tooManyAttempts:
                return "Too many attempts. Wait a few minutes and try again."
            case .accountRepairRequired(_, let message):
                return "Apple asks you to repair this account: \(message)"
            case .deviceAlreadyRegistered:
                return "This device is already registered with Apple."
            case .maximumAppIDLimitReached:
                return "This Apple ID has too many App IDs. Remove unused App IDs in the Apple Developer portal, then try again."
            default:
                return portal.errorDescription ?? "Apple returned an error."
            }
        }
        if let server = error as? ServerError {
            switch server {
            case .underlyingError(let code, let message):
                return "Apple server error \(code): \(message)"
            default:
                return server.errorDescription ?? "Apple server error."
            }
        }
        return error.localizedDescription
    }

    // MARK: Device

    func refreshDeviceStatus() async {
        guard !isCheckingDevice else { return }
        isCheckingDevice = true
        defer { isCheckingDevice = false }
        hasPairingFile = DeviceService.shared.hasPairingFile
        if !hasPairingFile {
            deviceStatus = DeviceStatus(
                vpnConnected: DeviceService.shared.isVPNInterfacePresent,
                reachable: false,
                udid: nil,
                message: "No pairing file yet. Import a pairing file first."
            )
            return
        }
        let result = await DeviceService.shared.checkReady()
        deviceStatus = Self.status(from: result)
    }

    private static func status(from result: DeviceService.ReadyResult) -> DeviceStatus {
        DeviceStatus(
            vpnConnected: result.vpnPresent,
            reachable: result.ready,
            udid: result.udid,
            message: result.ready ? "Device connected" : (result.errorText ?? "Not connected")
        )
    }

    func importPairing(url: URL) async {
        do {
            try DeviceService.shared.importPairing(from: url)
            hasPairingFile = true
            log("Pairing file imported.")
            notice = Notice(kind: .success, title: "Pairing file saved", message: "LocalHub will use it to connect to this device.")
            await DeviceService.shared.shutdown()
            await refreshDeviceStatus()
        } catch {
            presentError(error, title: "Could not import pairing file")
        }
    }

    func reconnectDevice() async {
        guard !isBusy else { return }
        busyTitle = "Reconnecting device…"
        defer { busyTitle = nil }
        await DeviceService.shared.shutdown()
        await refreshDeviceStatus()
    }

    func saveWireGuardConfig() {
        if WireGuardConfig.exportToDocuments() != nil {
            log("Saved WireGuard config to Files: On My iPad > LocalHub > \(WireGuardConfig.fileName).")
            notice = Notice(
                kind: .success,
                title: "WireGuard config saved",
                message: "Open the Files app and look in On My iPad > LocalHub for \(WireGuardConfig.fileName). In WireGuard, tap + > Create from file or archive and pick it."
            )
        } else {
            notice = Notice(kind: .error, title: "Could not save the WireGuard config", message: "Try again.")
        }
    }

    private func ensureDeviceReadyForJob() async throws {
        guard DeviceService.shared.hasPairingFile else { throw HubError.pairingMissing }
        let result = await DeviceService.shared.checkReady()
        deviceStatus = Self.status(from: result)
        guard result.ready, let udid = result.udid, !udid.isEmpty else {
            throw HubError.device(result.errorText ?? "The device is not ready.")
        }
    }

    // MARK: Apple sign-in

    func signIn(appleID: String, password: String) async {
        guard !isBusy else { return }
        let email = appleID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty, !password.isEmpty else {
            notice = Notice(kind: .error, title: "Missing details", message: "Enter your Apple ID and password.")
            return
        }
        busyTitle = "Contacting Apple…"
        defer {
            busyTitle = nil
            twoFactorPrompt = nil
        }
        do {
            let anisette = try await AnisetteService.shared.fetch()
            busyTitle = "Signing in…"
            let auth = try await DeveloperPortal.shared.authenticate(
                appleID: email,
                password: password,
                anisetteData: anisette,
                xcodeVersion: Self.xcodeVersion,
                verificationHandler: { [weak self] request in
                    guard let self else { throw HubError.message("Sign-in was cancelled.") }
                    return try await self.promptTwoFactor(request)
                }
            )
            busyTitle = "Loading teams…"
            let fetchedTeams = try await DeveloperPortal.shared.fetchTeams(for: auth.account, session: auth.session)
            guard !fetchedTeams.isEmpty else { throw DeveloperPortalError.noTeams }
            account = auth.account
            session = auth.session
            teams = fetchedTeams
            let storedTeamID = UserDefaults.standard.string(forKey: "selectedTeamID")
            selectedTeamID = fetchedTeams.first(where: { $0.identifier == storedTeamID })?.identifier ?? fetchedTeams.first?.identifier
            UserDefaults.standard.set(email, forKey: "lastAppleID")
            if let id = selectedTeamID { UserDefaults.standard.set(id, forKey: "selectedTeamID") }
            persistAuth()
            log("Signed in as \(auth.account.appleID).")
            notice = Notice(kind: .success, title: "Signed in", message: "Signed in as \(auth.account.appleID).")
            await prepareCertificateAfterSignIn()
        } catch {
            twoFactorPrompt = nil
            if let continuation = twoFactorContinuation {
                twoFactorContinuation = nil
                continuation.resume(returning: .cancel)
            }
            presentError(error, title: "Sign-in failed")
        }
    }

    private func promptTwoFactor(_ request: TwoFactorRequest) async throws -> TwoFactorResponse {
        busyTitle = "Waiting for two-factor code…"
        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<TwoFactorResponse, Error>) in
            if let old = twoFactorContinuation {
                old.resume(returning: .cancel)
            }
            twoFactorContinuation = continuation
            if var existing = twoFactorPrompt {
                existing.request = request
                twoFactorPrompt = existing
            } else {
                twoFactorPrompt = TwoFactorPrompt(id: UUID(), request: request)
            }
        }
    }

    func submitTwoFactor(_ response: TwoFactorResponse) {
        guard let continuation = twoFactorContinuation else { return }
        twoFactorContinuation = nil
        if case .cancel = response {
            twoFactorPrompt = nil
        }
        busyTitle = "Signing in…"
        continuation.resume(returning: response)
    }

    func cancelSignIn() {
        submitTwoFactor(.cancel)
    }

    private func persistAuth() {
        guard let account, let session else { return }
        if let data = try? JSONEncoder().encode(AuthSession(account: account, session: session)) {
            KeychainStore.set(data, for: "auth-session")
        }
        if let data = try? JSONEncoder().encode(teams) {
            KeychainStore.set(data, for: "teams")
        }
    }

    private func loadStoredAuth() {
        guard let data = KeychainStore.data(for: "auth-session"),
              let auth = try? JSONDecoder().decode(AuthSession.self, from: data),
              auth.session.isValid else { return }
        account = auth.account
        session = auth.session
        if let teamData = KeychainStore.data(for: "teams"),
           let savedTeams = try? JSONDecoder().decode([Team].self, from: teamData) {
            teams = savedTeams
        }
        let storedTeamID = UserDefaults.standard.string(forKey: "selectedTeamID")
        selectedTeamID = teams.first(where: { $0.identifier == storedTeamID })?.identifier ?? teams.first?.identifier
        if let id = selectedTeamID {
            loadCertificateFromKeychain(teamID: id)
        }
    }

    func selectTeam(_ team: Team) {
        selectedTeamID = team.identifier
        UserDefaults.standard.set(team.identifier, forKey: "selectedTeamID")
        loadCertificateFromKeychain(teamID: team.identifier)
        portalCertificates = []
        certificateCache = [:]
        log("Selected team \(team.name).")
    }

    func signOut() {
        session = nil
        account = nil
        teams = []
        selectedTeamID = nil
        certificate = nil
        portalCertificates = []
        certificateCache = [:]
        KeychainStore.delete("auth-session")
        KeychainStore.delete("teams")
        UserDefaults.standard.removeObject(forKey: "selectedTeamID")
        log("Signed out.")
        notice = Notice(kind: .info, title: "Signed out", message: "The Apple session was removed from this device. Installed apps and the pairing file stay.")
    }

    // MARK: Certificates

    func loadKeyStore(for teamID: String) -> KeyStore? {
        guard let der = KeychainStore.data(for: "cert-der-\(teamID)"),
              let key = KeychainStore.data(for: "cert-key-\(teamID)"),
              let cert = X509Certificate(data: der) else { return nil }
        return KeyStore(certificate: cert, privateKey: key)
    }

    private func storeKeyStore(_ keyStore: KeyStore, teamID: String) throws {
        guard let der = keyStore.certificate.data else {
            throw HubError.message("The certificate has no data.")
        }
        KeychainStore.set(der, for: "cert-der-\(teamID)")
        KeychainStore.set(keyStore.privateKey, for: "cert-key-\(teamID)")
        var known = UserDefaults.standard.stringArray(forKey: "knownTeamIDs") ?? []
        if !known.contains(teamID) {
            known.append(teamID)
            UserDefaults.standard.set(known, forKey: "knownTeamIDs")
        }
        let summary = CertificateSummary(
            serial: keyStore.certificate.serialNumber,
            name: keyStore.certificate.name,
            machineName: keyStore.certificate.machineName,
            expiresAt: keyStore.certificate.expiryDate,
            teamID: teamID
        )
        if let data = try? JSONEncoder().encode(summary) {
            KeychainStore.set(data, for: "cert-summary-\(teamID)")
        }
    }

    private func setCertificate(_ keyStore: KeyStore, teamID: String) {
        certificate = CertificateSummary(
            serial: keyStore.certificate.serialNumber,
            name: keyStore.certificate.name,
            machineName: keyStore.certificate.machineName,
            expiresAt: keyStore.certificate.expiryDate,
            teamID: teamID
        )
    }

    private func loadCertificateFromKeychain(teamID: String) {
        guard loadKeyStore(for: teamID) != nil,
              let data = KeychainStore.data(for: "cert-summary-\(teamID)"),
              let summary = try? JSONDecoder().decode(CertificateSummary.self, from: data) else {
            certificate = nil
            return
        }
        certificate = summary
    }

    private func cachePortal(_ certs: [X509Certificate], currentSerial: String?) {
        certificateCache = [:]
        for cert in certs {
            certificateCache[cert.serialNumber] = cert
        }
        let current = (currentSerial ?? certificate?.serial)?.lowercased()
        portalCertificates = certs.map { cert in
            PortalCertificate(
                serial: cert.serialNumber,
                name: cert.name,
                machineName: cert.machineName,
                expiresAt: cert.expiryDate,
                isCurrent: cert.serialNumber.lowercased() == current
            )
        }.sorted { $0.expiresAt < $1.expiresAt }
    }

    private func prepareCertificateAfterSignIn() async {
        guard let team = selectedTeam, let session = session else { return }
        if loadKeyStore(for: team.identifier) != nil {
            loadCertificateFromKeychain(teamID: team.identifier)
            return
        }
        certificate = nil
        busyTitle = "Checking certificates…"
        do {
            let certs = try await DeveloperPortal.shared.fetchCertificates(for: team, session: session)
            cachePortal(certs, currentSerial: nil)
            if certs.isEmpty {
                busyTitle = "Creating certificate…"
                await createCertificateInternal(showNotice: false)
                if certificate != nil {
                    notice = Notice(kind: .success, title: "Signed in", message: "A new signing certificate was created for this device.")
                }
            } else {
                notice = Notice(
                    kind: .info,
                    title: "Signed in",
                    message: "Apple already has \(certs.count) certificate(s) for this team. Open Certificates to review them. LocalHub never revokes certificates on its own."
                )
            }
        } catch {
            notice = Notice(kind: .info, title: "Signed in", message: "Could not check certificates: \(Self.friendlyMessage(for: error))")
        }
    }

    private func createCertificateInternal(showNotice: Bool) async {
        guard let team = selectedTeam, let session = session else { return }
        do {
            let machineName = "LocalHub - \(UIDevice.current.name)"
            let keyStore = try await DeveloperPortal.shared.addCertificate(machineName: machineName, type: .development, to: team, session: session)
            try storeKeyStore(keyStore, teamID: team.identifier)
            setCertificate(keyStore, teamID: team.identifier)
            log("Created certificate \(keyStore.certificate.serialNumber).")
            if let certs = try? await DeveloperPortal.shared.fetchCertificates(for: team, session: session) {
                cachePortal(certs, currentSerial: keyStore.certificate.serialNumber)
            }
            if showNotice {
                notice = Notice(kind: .success, title: "Certificate ready", message: "Serial \(keyStore.certificate.serialNumber). \(Self.expiryText(keyStore.certificate.expiryDate))")
            }
        } catch {
            let message = Self.friendlyMessage(for: error)
            log("Create certificate failed: \(message)")
            if showNotice {
                notice = Notice(kind: .error, title: "Could not create certificate", message: message)
            }
        }
    }

    func createCertificate() async {
        guard !isBusy else { return }
        guard selectedTeam != nil, session != nil else {
            notice = Notice(kind: .error, title: "Not signed in", message: "Sign in with your Apple ID first.")
            return
        }
        busyTitle = "Creating certificate…"
        defer { busyTitle = nil }
        await createCertificateInternal(showNotice: true)
    }

    func refreshPortalCertificates() async {
        guard !isBusy, !isLoadingCertificates else { return }
        guard let team = selectedTeam, let session = session else {
            notice = Notice(kind: .error, title: "Not signed in", message: "Sign in with your Apple ID first.")
            return
        }
        isLoadingCertificates = true
        defer { isLoadingCertificates = false }
        do {
            let certs = try await DeveloperPortal.shared.fetchCertificates(for: team, session: session)
            cachePortal(certs, currentSerial: certificate?.serial)
            log("Loaded \(certs.count) certificate(s) from Apple.")
        } catch {
            presentError(error, title: "Could not load certificates")
        }
    }

    func revokeCertificate(serial: String) async {
        guard !isBusy else { return }
        guard let team = selectedTeam, let session = session else { return }
        busyTitle = "Revoking certificate…"
        defer { busyTitle = nil }
        do {
            var target = certificateCache[serial]
            if target == nil {
                let certs = try await DeveloperPortal.shared.fetchCertificates(for: team, session: session)
                cachePortal(certs, currentSerial: certificate?.serial)
                target = certs.first(where: { $0.serialNumber == serial })
            }
            guard let cert = target else {
                notice = Notice(kind: .error, title: "Certificate not found", message: "Reload the certificate list and try again.")
                return
            }
            _ = try await DeveloperPortal.shared.revokeCertificate(cert, for: team, session: session)
            log("Revoked certificate \(serial).")
            if certificate?.serial.lowercased() == serial.lowercased() {
                KeychainStore.delete("cert-der-\(team.identifier)")
                KeychainStore.delete("cert-key-\(team.identifier)")
                KeychainStore.delete("cert-summary-\(team.identifier)")
                certificate = nil
            }
            if let certs = try? await DeveloperPortal.shared.fetchCertificates(for: team, session: session) {
                cachePortal(certs, currentSerial: certificate?.serial)
            } else {
                portalCertificates.removeAll { $0.serial == serial }
            }
            notice = Notice(kind: .success, title: "Certificate revoked", message: "Apps signed with this certificate stop opening. Create a new certificate, then install again.")
        } catch {
            presentError(error, title: "Could not revoke certificate")
        }
    }

    func exportCertificate(password: String) -> URL? {
        guard let team = selectedTeam, let keyStore = loadKeyStore(for: team.identifier) else {
            notice = Notice(kind: .error, title: "No certificate", message: "Create a certificate first.")
            return nil
        }
        do {
            let p12 = try keyStore.exportP12(password: password.isEmpty ? nil : password)
            let name = "LocalHub-\(keyStore.certificate.serialNumber).p12"
            let url = AppPaths.exportsDir.appendingPathComponent(name)
            try p12.write(to: url, options: .atomic)
            log("Exported certificate to Documents/Exports/\(name).")
            return url
        } catch {
            presentError(error, title: "Export failed")
            return nil
        }
    }

    // MARK: Install / refresh / remove

    @discardableResult
    func installImportedIPA(url: URL) async -> Bool {
        guard !isBusy else { return false }
        let secured = url.startAccessingSecurityScopedResource()
        defer { if secured { url.stopAccessingSecurityScopedResource() } }
        do {
            AppPaths.ensure(AppPaths.workDir)
            let temp = AppPaths.workDir.appendingPathComponent("import-\(UUID().uuidString).ipa")
            AppPaths.removeItemIfExists(temp)
            try FileManager.default.copyItem(at: url, to: temp)
            return await installIPA(at: temp, sourceURL: nil, sourceAppID: nil, existing: nil)
        } catch {
            presentError(error, title: "Could not read the .ipa file")
            return false
        }
    }

    @discardableResult
    func installIPA(at ipaURL: URL, sourceURL: String?, sourceAppID: String?, existing: AppRecord?) async -> Bool {
        guard !isBusy else { return false }
        defer {
            busyTitle = nil
            cleanupWorkDir()
        }
        do {
            guard let team = selectedTeam, let session = session else { throw HubError.notSignedIn }
            guard let keyStore = loadKeyStore(for: team.identifier) else { throw HubError.noCertificate }
            guard keyStore.certificate.expiryDate > Date() else {
                throw HubError.message("Your signing certificate has expired. Create a new certificate in Certificates.")
            }

            busyTitle = "Connecting to device…"
            try await ensureDeviceReadyForJob()
            let udid: String
            if let knownUDID = deviceStatus.udid, !knownUDID.isEmpty {
                udid = knownUDID
            } else {
                udid = try await DeviceService.shared.fetchUDID()
            }

            busyTitle = "Reading app package…"
            let workDir = AppPaths.workDir.appendingPathComponent("unpack-\(UUID().uuidString)")
            AppPaths.ensure(workDir)
            let appURL = try FileManager.default.unzipAppBundle(at: ipaURL, to: workDir)
            guard let appBundle = AppBundle(fileURL: appURL) else {
                throw HubError.message("This .ipa does not contain a valid app bundle.")
            }

            let portal = DeveloperPortal.shared
            busyTitle = "Registering device with Apple…"
            try await ensureDeviceRegistered(udid: udid, team: team, session: session, portal: portal)

            busyTitle = "Preparing profiles…"
            var appIDs = try await portal.fetchAppIDs(for: team, session: session)
            var profiles: [ProvisioningProfile] = []
            let deviceType = Self.currentDeviceType
            for bundle in appBundle.allAppBundles {
                let appID = try await ensureAppID(for: bundle, displayName: appBundle.name, appIDs: &appIDs, team: team, session: session, portal: portal)
                let profile = try await portal.downloadProvisioningProfile(for: appID, isTeamProfile: true, subPlatform: nil, deviceType: deviceType, team: team, session: session)
                profiles.append(profile)
            }

            busyTitle = "Signing \(appBundle.name)…"
            removeCodeSignatureFolders(for: appBundle)
            let signer = AppBundleSigner(team: team, keyStore: keyStore)
            try await signer.signApp(at: appURL, provisioningProfiles: profiles)

            busyTitle = "Sending to device…"
            try await DeviceService.shared.sendAppBundle(bundleID: appBundle.bundleIdentifier, appURL: appURL)

            busyTitle = "Installing…"
            try await DeviceService.shared.installAppBundle(bundleID: appBundle.bundleIdentifier, appName: appURL.lastPathComponent)

            let record = saveInstalledRecord(
                appBundle: appBundle,
                ipaURL: ipaURL,
                profiles: profiles,
                team: team,
                certificateSerial: keyStore.certificate.serialNumber,
                sourceURL: sourceURL,
                sourceAppID: sourceAppID,
                existing: existing
            )
            log("Installed \(record.name) \(record.version) (\(record.bundleIdentifier)).")
            notice = Notice(kind: .success, title: "Installed", message: "\(record.name) \(record.version) is on your device. \(Self.expiryText(record.expiresAt))")
            return true
        } catch {
            let message = Self.friendlyMessage(for: error)
            log("Install failed: \(message)")
            notice = Notice(kind: .error, title: "Install failed", message: message)
            return false
        }
    }

    private func removeCodeSignatureFolders(for appBundle: AppBundle) {
        let fm = FileManager.default
        for bundle in appBundle.allAppBundles {
            let sig = bundle.fileURL.appendingPathComponent("_CodeSignature")
            if fm.fileExists(atPath: sig.path) {
                try? fm.removeItem(at: sig)
            }
        }
    }

    private func cleanupWorkDir() {
        let fm = FileManager.default
        if let items = try? fm.contentsOfDirectory(at: AppPaths.workDir, includingPropertiesForKeys: nil) {
            for item in items {
                try? fm.removeItem(at: item)
            }
        }
    }

    private func ensureDeviceRegistered(udid: String, team: Team, session: Session, portal: DeveloperPortal) async throws {
        let devices = try await portal.fetchDevices(for: team, types: [.iPhone, .iPad], session: session)
        if devices.contains(where: { $0.identifier.caseInsensitiveCompare(udid) == .orderedSame }) {
            return
        }
        do {
            _ = try await portal.registerDevice(name: UIDevice.current.name, identifier: udid, type: Self.currentDeviceType, team: team, session: session)
            log("Registered this device with Apple.")
        } catch let error as DeveloperPortalError {
            if case .deviceAlreadyRegistered = error { return }
            throw error
        }
    }

    private func ensureAppID(for bundle: AppBundle, displayName: String, appIDs: inout [AppID], team: Team, session: Session, portal: DeveloperPortal) async throws -> AppID {
        if let existing = appIDs.first(where: { $0.bundleIdentifier.caseInsensitiveCompare(bundle.bundleIdentifier) == .orderedSame }) {
            return existing
        }
        let rawName: String
        if bundle.isExtension {
            rawName = "\(displayName) \(bundle.name)"
        } else {
            rawName = bundle.name.isEmpty ? displayName : bundle.name
        }
        let name = Self.sanitizeAppIDName(rawName)
        let created = try await portal.addAppID(withName: name, bundleIdentifier: bundle.bundleIdentifier, team: team, session: session)
        appIDs.append(created)
        log("Registered App ID \(created.bundleIdentifier).")
        return created
    }

    private func saveInstalledRecord(
        appBundle: AppBundle,
        ipaURL: URL,
        profiles: [ProvisioningProfile],
        team: Team,
        certificateSerial: String,
        sourceURL: String?,
        sourceAppID: String?,
        existing: AppRecord?
    ) -> AppRecord {
        let fm = FileManager.default
        let prior = existing ?? apps.first(where: { $0.bundleIdentifier == appBundle.bundleIdentifier })

        let ipaName = "\(appBundle.bundleIdentifier).ipa"
        let ipaDest = AppPaths.ipaDir.appendingPathComponent(ipaName)
        var storedIPASize: Int64?
        if ipaURL.standardizedFileURL == ipaDest.standardizedFileURL {
            if let attrs = try? fm.attributesOfItem(atPath: ipaDest.path) {
                storedIPASize = (attrs[.size] as? NSNumber)?.int64Value
            }
        } else {
            do {
                AppPaths.removeItemIfExists(ipaDest)
                try fm.copyItem(at: ipaURL, to: ipaDest)
                let attrs = try fm.attributesOfItem(atPath: ipaDest.path)
                storedIPASize = (attrs[.size] as? NSNumber)?.int64Value
            } catch {
                log("Could not save a copy of the .ipa: \(error.localizedDescription)")
            }
        }

        var iconName: String?
        if let iconURL = appBundle.iconURL, let data = try? Data(contentsOf: iconURL) {
            let dest = AppPaths.iconsDir.appendingPathComponent("\(appBundle.bundleIdentifier).png")
            if (try? data.write(to: dest, options: .atomic)) != nil {
                iconName = dest.lastPathComponent
            }
        }

        let expiresAt = profiles.map { $0.expirationDate }.min()
        let record = AppRecord(
            bundleIdentifier: appBundle.bundleIdentifier,
            name: appBundle.name,
            version: appBundle.version,
            buildVersion: appBundle.buildVersion,
            iconFile: iconName ?? prior?.iconFile,
            installedAt: prior?.installedAt ?? Date(),
            refreshedAt: Date(),
            expiresAt: expiresAt,
            certificateSerial: certificateSerial,
            teamID: team.identifier,
            teamName: team.name,
            sourceURL: sourceURL,
            sourceAppID: sourceAppID,
            storedIPAFile: storedIPASize != nil ? ipaName : prior?.storedIPAFile,
            storedIPASize: storedIPASize ?? prior?.storedIPASize
        )
        if let idx = apps.firstIndex(where: { $0.bundleIdentifier == record.bundleIdentifier }) {
            apps[idx] = record
        } else {
            apps.append(record)
        }
        persistLibrary()
        return record
    }

    @discardableResult
    func installFromSource(_ app: SourceApp, source: AppSource) async -> Bool {
        guard !isBusy else { return false }
        guard let version = app.latestVersion, let url = URL(string: version.downloadURL) else {
            notice = Notice(kind: .error, title: "No download", message: "This source has no download link for \(app.name).")
            return false
        }
        busyTitle = "Downloading \(app.name)…"
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 120
            let (tempURL, response) = try await URLSession.shared.download(for: request)
            if let http = response as? HTTPURLResponse, !(200..<300).contains(http.statusCode) {
                throw HubError.message("The download failed with HTTP \(http.statusCode).")
            }
            AppPaths.ensure(AppPaths.workDir)
            let ipaURL = AppPaths.workDir.appendingPathComponent("download-\(UUID().uuidString).ipa")
            AppPaths.removeItemIfExists(ipaURL)
            try FileManager.default.moveItem(at: tempURL, to: ipaURL)
            busyTitle = nil
            let existing = apps.first(where: { $0.bundleIdentifier == app.bundleIdentifier })
            return await installIPA(at: ipaURL, sourceURL: source.urlString, sourceAppID: app.bundleIdentifier, existing: existing)
        } catch {
            busyTitle = nil
            presentError(error, title: "Download failed")
            return false
        }
    }

    @discardableResult
    func refreshApp(_ record: AppRecord) async -> Bool {
        guard !isBusy else { return false }
        if let sourceURLString = record.sourceURL, let source = sources.first(where: { $0.urlString == sourceURLString }) {
            await ensureSourceLoaded(source)
            if let doc = sourceDocuments[source.urlString], let app = doc.apps.first(where: { $0.bundleIdentifier == record.bundleIdentifier }) {
                return await installFromSource(app, source: source)
            }
        }
        if let file = record.storedIPAFile {
            let url = AppPaths.ipaDir.appendingPathComponent(file)
            if FileManager.default.fileExists(atPath: url.path) {
                return await installIPA(at: url, sourceURL: record.sourceURL, sourceAppID: record.sourceAppID, existing: record)
            }
        }
        notice = Notice(kind: .error, title: "Cannot refresh", message: "\(record.name) has no saved .ipa and no working source. Install the .ipa again.")
        return false
    }

    func refreshAllApps() async {
        guard !isBusy else { return }
        guard !apps.isEmpty else {
            notice = Notice(kind: .info, title: "No apps yet", message: "Install an .ipa first.")
            return
        }
        do {
            try await ensureDeviceReadyForJob()
        } catch {
            presentError(error, title: "Device not ready")
            return
        }
        let snapshot = apps
        var failed = 0
        for record in snapshot {
            let ok = await refreshApp(record)
            if !ok { failed += 1 }
        }
        if failed == 0 {
            notice = Notice(kind: .success, title: "Refresh complete", message: "All \(snapshot.count) app(s) were signed again and installed.")
        } else {
            notice = Notice(kind: .error, title: "Refresh finished with errors", message: "\(failed) of \(snapshot.count) app(s) failed. Check the log for details.")
        }
    }

    func removeApp(_ record: AppRecord) async {
        guard !isBusy else { return }
        busyTitle = "Removing \(record.name)…"
        defer { busyTitle = nil }
        do {
            try await ensureDeviceReadyForJob()
            try await DeviceService.shared.removeApp(bundleID: record.bundleIdentifier)
            if let file = record.storedIPAFile {
                AppPaths.removeItemIfExists(AppPaths.ipaDir.appendingPathComponent(file))
            }
            if let icon = record.iconFile {
                AppPaths.removeItemIfExists(AppPaths.iconsDir.appendingPathComponent(icon))
            }
            apps.removeAll { $0.bundleIdentifier == record.bundleIdentifier }
            persistLibrary()
            log("Removed \(record.name).")
            notice = Notice(kind: .success, title: "App removed", message: "\(record.name) was removed from your device.")
        } catch {
            presentError(error, title: "Could not remove app")
        }
    }

    func performBackgroundRefresh() async -> Bool {
        guard autoRefreshEnabled, isSignedIn, !apps.isEmpty, !isBusy else { return true }
        do {
            try await ensureDeviceReadyForJob()
        } catch {
            log("Background refresh skipped: \(Self.friendlyMessage(for: error))")
            return false
        }
        let due = apps.filter { record in
            guard let expiresAt = record.expiresAt else { return false }
            return expiresAt.timeIntervalSinceNow < 48 * 60 * 60
        }
        guard !due.isEmpty else { return true }
        var allOK = true
        for record in due {
            if Task.isCancelled { return false }
            let ok = await refreshApp(record)
            if !ok { allOK = false }
        }
        log("Background refresh finished for \(due.count) app(s).")
        return allOK
    }

    // MARK: Sources

    func addSource(urlString: String) async {
        guard !isBusy else { return }
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let withScheme = trimmed.contains("://") ? trimmed : "https://\(trimmed)"
        guard let url = URL(string: withScheme), let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            notice = Notice(kind: .error, title: "Invalid URL", message: "Enter a full URL that starts with https://")
            return
        }
        if sources.contains(where: { $0.urlString == url.absoluteString }) {
            notice = Notice(kind: .info, title: "Source already added", message: "This source is already in your list.")
            return
        }
        busyTitle = "Loading source…"
        defer { busyTitle = nil }
        do {
            let doc = try await SourceService.fetchDocument(from: url)
            let source = AppSource(urlString: url.absoluteString, name: doc.name, iconURL: doc.iconURL, addedAt: Date(), lastFetchedAt: Date())
            sources.append(source)
            sourceDocuments[source.urlString] = doc
            persistSources()
            log("Added source \(doc.name) (\(doc.apps.count) apps).")
            notice = Notice(kind: .success, title: "Source added", message: "\(doc.name) has \(doc.apps.count) app(s).")
        } catch {
            presentError(error, title: "Could not add source")
        }
    }

    func refreshSource(_ source: AppSource) async {
        guard !isBusy else { return }
        guard let url = URL(string: source.urlString) else { return }
        busyTitle = "Loading \(source.displayName)…"
        defer { busyTitle = nil }
        do {
            let doc = try await SourceService.fetchDocument(from: url)
            sourceDocuments[source.urlString] = doc
            if let idx = sources.firstIndex(where: { $0.urlString == source.urlString }) {
                sources[idx].name = doc.name
                sources[idx].iconURL = doc.iconURL
                sources[idx].lastFetchedAt = Date()
                persistSources()
            }
        } catch {
            presentError(error, title: "Could not load source")
        }
    }

    func removeSource(_ source: AppSource) {
        sources.removeAll { $0.urlString == source.urlString }
        sourceDocuments.removeValue(forKey: source.urlString)
        persistSources()
        log("Removed source \(source.displayName).")
    }

    @discardableResult
    func ensureSourceLoaded(_ source: AppSource) async -> Bool {
        if sourceDocuments[source.urlString] != nil { return true }
        guard let url = URL(string: source.urlString) else { return false }
        do {
            let doc = try await SourceService.fetchDocument(from: url)
            sourceDocuments[source.urlString] = doc
            return true
        } catch {
            log("Could not load source \(source.displayName): \(Self.friendlyMessage(for: error))")
            return false
        }
    }

    // MARK: Persistence

    private func loadLibrary() {
        guard let data = try? Data(contentsOf: AppPaths.libraryFile),
              let decoded = try? JSONDecoder().decode([AppRecord].self, from: data) else { return }
        apps = decoded
    }

    private func persistLibrary() {
        if let data = try? JSONEncoder().encode(apps) {
            try? data.write(to: AppPaths.libraryFile, options: .atomic)
        }
    }

    private func loadSources() {
        guard let data = try? Data(contentsOf: AppPaths.sourcesFile),
              let decoded = try? JSONDecoder().decode([AppSource].self, from: data) else { return }
        sources = decoded
    }

    private func persistSources() {
        if let data = try? JSONEncoder().encode(sources) {
            try? data.write(to: AppPaths.sourcesFile, options: .atomic)
        }
    }

    // MARK: Settings

    func setAutoRefresh(_ enabled: Bool) {
        autoRefreshEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "autoRefreshEnabled")
        if enabled {
            BackgroundRefreshManager.schedule()
        }
    }

    func setAppearance(_ value: AppAppearance) {
        appearance = value
        UserDefaults.standard.set(value.rawValue, forKey: "appearance")
    }

    func setOverridePeerIP(_ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        DeviceService.shared.overridePeerIP = trimmed
    }

    func deleteAllLocalData() async {
        let knownTeamIDs = Set(teams.map { $0.identifier }).union(UserDefaults.standard.stringArray(forKey: "knownTeamIDs") ?? [])
        await DeviceService.shared.shutdown()
        for id in knownTeamIDs {
            KeychainStore.delete("cert-der-\(id)")
            KeychainStore.delete("cert-key-\(id)")
            KeychainStore.delete("cert-summary-\(id)")
        }
        for key in ["auth-session", "teams", "anisette-id", "anisette-adi"] {
            KeychainStore.delete(key)
        }
        for key in ["selectedTeamID", "lastAppleID", "overrideTunnelPeerIp", "knownTeamIDs"] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        let fm = FileManager.default
        AppPaths.removeItemIfExists(AppPaths.pairingFile)
        AppPaths.removeItemIfExists(AppPaths.libraryFile)
        AppPaths.removeItemIfExists(AppPaths.sourcesFile)
        for dir in [AppPaths.ipaDir, AppPaths.iconsDir, AppPaths.anisetteDir, AppPaths.exportsDir, AppPaths.workDir] {
            if let items = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
                for item in items {
                    try? fm.removeItem(at: item)
                }
            }
        }
        session = nil
        account = nil
        teams = []
        selectedTeamID = nil
        certificate = nil
        portalCertificates = []
        certificateCache = [:]
        apps = []
        sources = []
        sourceDocuments = [:]
        hasPairingFile = false
        deviceStatus = DeviceStatus()
        logs = []
        notice = Notice(kind: .info, title: "Local data deleted", message: "Pairing file, apps, sources, certificate and Apple session were removed from this device.")
    }

    // MARK: Helpers

    static var currentDeviceType: DeviceType {
        UIDevice.current.userInterfaceIdiom == .pad ? .iPad : .iPhone
    }

    static func sanitizeAppIDName(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: " "))
        let filtered = String(raw.unicodeScalars.filter { allowed.contains($0) })
        let collapsed = filtered.split(separator: " ").joined(separator: " ")
        let trimmed = String(collapsed.prefix(50))
        return trimmed.isEmpty ? "LocalHub App" : trimmed
    }

    static func expiryText(_ date: Date?) -> String {
        guard let date else { return "Expiry date unknown." }
        if date <= Date() { return "Expired on \(dateFormatter.string(from: date))." }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: Date()), to: cal.startOfDay(for: date)).day ?? 0
        if days <= 0 { return "Expires today." }
        return "Expires \(dateFormatter.string(from: date)) (\(days) day\(days == 1 ? "" : "s"))."
    }

    static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f
    }()
}
