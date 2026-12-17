import Foundation
import SideSign

// MARK: - Errors

enum HubError: LocalizedError {
    case message(String)
    case pairingMissing
    case notSignedIn
    case noCertificate
    case device(String)
    case pairing(String)

    var errorDescription: String? {
        switch self {
        case .message(let text): return text
        case .pairingMissing: return "No pairing file yet. Import a pairing file first."
        case .notSignedIn: return "Sign in with your Apple ID first."
        case .noCertificate: return "No signing certificate yet. Open Certificates and create one."
        case .device(let text): return text
        case .pairing(let text): return text
        }
    }
}

// MARK: - Library

struct AppRecord: Codable, Identifiable, Hashable {
    var id: String { bundleIdentifier }
    var bundleIdentifier: String
    var name: String
    var version: String
    var buildVersion: String
    var iconFile: String?
    var installedAt: Date
    var refreshedAt: Date
    var expiresAt: Date?
    var certificateSerial: String?
    var teamID: String?
    var teamName: String?
    var sourceURL: String?
    var sourceAppID: String?
    var storedIPAFile: String?
    var storedIPASize: Int64?

    var isFromSource: Bool { sourceURL != nil }
}

// MARK: - Certificates

struct CertificateSummary: Codable, Equatable {
    var serial: String
    var name: String
    var machineName: String?
    var expiresAt: Date
    var teamID: String
}

struct PortalCertificate: Identifiable, Equatable {
    var id: String { serial }
    var serial: String
    var name: String
    var machineName: String?
    var expiresAt: Date
    var isCurrent: Bool
}

// MARK: - Device / UI state

struct DeviceStatus: Equatable {
    var vpnConnected: Bool = false
    var reachable: Bool = false
    var udid: String?
    var message: String = "Not checked yet"
}

struct Notice: Identifiable, Equatable {
    enum Kind: Equatable { case success, error, info }
    let id = UUID()
    let kind: Kind
    let title: String
    let message: String
}

struct TwoFactorPrompt: Identifiable {
    let id: UUID
    var request: TwoFactorRequest
}

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
}

struct LogLine: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let text: String
}

// MARK: - App sources (AltStore / SideStore JSON format)

struct AppSource: Codable, Identifiable, Hashable {
    var id: String { urlString }
    var urlString: String
    var name: String?
    var iconURL: String?
    var addedAt: Date
    var lastFetchedAt: Date?

    var displayName: String {
        if let name, !name.isEmpty { return name }
        return URL(string: urlString)?.host ?? urlString
    }
}

struct SourceNewsItem: Decodable, Hashable {
    let title: String?
    let caption: String?
    let date: String?
}

struct SourceDocument: Decodable {
    let name: String
    let identifier: String?
    let iconURL: String?
    let subtitle: String?
    let description: String?
    let apps: [SourceApp]
    let news: [SourceNewsItem]?

    enum CodingKeys: String, CodingKey {
        case name, identifier, iconURL, subtitle, description, apps, news
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Source"
        self.identifier = try c.decodeIfPresent(String.self, forKey: .identifier)
        self.iconURL = try c.decodeIfPresent(String.self, forKey: .iconURL)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        self.description = try c.decodeIfPresent(String.self, forKey: .description)
        self.apps = try c.decodeIfPresent([SourceApp].self, forKey: .apps) ?? []
        self.news = try c.decodeIfPresent([SourceNewsItem].self, forKey: .news)
    }
}

struct SourceApp: Decodable, Identifiable, Hashable {
    let name: String
    let bundleIdentifier: String
    let developerName: String?
    let subtitle: String?
    let localizedDescription: String?
    let iconURL: String?
    let tintColor: String?
    let versions: [SourceVersion]
    let beta: Bool?

    var id: String { bundleIdentifier }

    enum CodingKeys: String, CodingKey {
        case name, bundleIdentifier, developerName, subtitle, localizedDescription, iconURL, tintColor, versions, beta
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.name = try c.decode(String.self, forKey: .name)
        self.bundleIdentifier = try c.decode(String.self, forKey: .bundleIdentifier)
        self.developerName = try c.decodeIfPresent(String.self, forKey: .developerName)
        self.subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle)
        self.localizedDescription = try c.decodeIfPresent(String.self, forKey: .localizedDescription)
        self.iconURL = try c.decodeIfPresent(String.self, forKey: .iconURL)
        self.tintColor = try c.decodeIfPresent(String.self, forKey: .tintColor)
        self.versions = try c.decodeIfPresent([SourceVersion].self, forKey: .versions) ?? []
        self.beta = try c.decodeIfPresent(Bool.self, forKey: .beta)
    }

    var latestVersion: SourceVersion? {
        let stable = versions.filter { !($0.beta ?? false) }
        let pool = stable.isEmpty ? versions : stable
        return pool.max(by: { $0.sortDate < $1.sortDate }) ?? versions.first
    }

    var summary: String {
        if let localizedDescription, !localizedDescription.isEmpty { return localizedDescription }
        return subtitle ?? ""
    }
}

struct SourceVersion: Decodable, Hashable {
    let version: String
    let date: String?
    let localizedDescription: String?
    let downloadURL: String
    let size: Int64?
    let minOSVersion: String?
    let beta: Bool?
    let sha256: String?

    enum CodingKeys: String, CodingKey {
        case version, date, localizedDescription, downloadURL, size, minOSVersion, beta, sha256
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decode(String.self, forKey: .version)
        self.date = try c.decodeIfPresent(String.self, forKey: .date)
        self.localizedDescription = try c.decodeIfPresent(String.self, forKey: .localizedDescription)
        self.downloadURL = try c.decode(String.self, forKey: .downloadURL)
        self.size = try c.decodeIfPresent(Int64.self, forKey: .size)
        self.minOSVersion = try c.decodeIfPresent(String.self, forKey: .minOSVersion)
        self.beta = try c.decodeIfPresent(Bool.self, forKey: .beta)
        self.sha256 = try c.decodeIfPresent(String.self, forKey: .sha256)
    }

    var sortDate: Date {
        guard let date else { return .distantPast }
        return SourceVersion.isoFormatter.date(from: date)
            ?? SourceVersion.isoFormatterNoFraction.date(from: date)
            ?? SourceVersion.dateOnlyFormatter.date(from: date)
            ?? .distantPast
    }

    static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static let isoFormatterNoFraction: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
}
