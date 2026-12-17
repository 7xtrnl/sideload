import Foundation

enum AppPaths {
    static let bundleIdentifier = "com.localhub.app"

    static var appSupport: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return ensure(base.appendingPathComponent("LocalHub", isDirectory: true))
    }

    static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var pairingFile: URL { appSupport.appendingPathComponent("pairing.plist") }
    static var anisetteDir: URL { appSupport.appendingPathComponent(".anisette", isDirectory: true) }
    static var workDir: URL { ensure(appSupport.appendingPathComponent("work", isDirectory: true)) }
    static var ipaDir: URL { ensure(appSupport.appendingPathComponent("IPAs", isDirectory: true)) }
    static var iconsDir: URL { ensure(appSupport.appendingPathComponent("Icons", isDirectory: true)) }
    static var exportsDir: URL { ensure(documents.appendingPathComponent("Exports", isDirectory: true)) }
    static var libraryFile: URL { appSupport.appendingPathComponent("library.json") }
    static var sourcesFile: URL { appSupport.appendingPathComponent("sources.json") }

    @discardableResult
    static func ensure(_ url: URL) -> URL {
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        }
        return url
    }

    static func removeItemIfExists(_ url: URL) {
        if FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
