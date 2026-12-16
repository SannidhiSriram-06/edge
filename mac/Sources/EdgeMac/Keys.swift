import Foundation

/// The person's Tavily key, in a file only they can read. (A Keychain item is tied to the app's code
/// signature, which an unsigned build changes every time it is rebuilt.)
enum TavilyKey {
    private static var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Edge Swift/tavily-key")
    }

    static var value: String? {
        (try? String(contentsOf: file, encoding: .utf8)).flatMap { $0.isEmpty ? nil : $0 }
    }

    static func save(_ key: String?) throws {
        let files = FileManager.default
        guard let key, !key.isEmpty else {
            if files.fileExists(atPath: file.path) { try files.removeItem(at: file) }
            return
        }
        try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Created private before the key goes in.
        guard files.createFile(atPath: file.path, contents: nil, attributes: [.posixPermissions: 0o600]) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try Data(key.utf8).write(to: file)
    }
}

/// The Exa key the service holds for fact checks. The service never sends it back, so showing it reads
/// the service's own file; only the service writes it.
func savedExaKey() -> String? {
    struct Entry: Decodable { let type: String?; let key: String? }
    struct Auth: Decodable { let exa: Entry? }
    let file = URL(fileURLWithPath: NSHomeDirectory() + "/.magnitude/auth.json")
    return (try? JSONDecoder().decode(Auth.self, from: Data(contentsOf: file)))?.exa?.key
}

/// A key with all but its ends hidden.
func masked(_ key: String) -> String {
    key.count > 12 ? "\(key.prefix(4))••••••••\(key.suffix(4))" : "••••••••"
}
