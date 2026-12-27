//
//  IconCatalog.swift
//  CrossRPC
//
//  Created by cranci on 24/12/2026.
//

import Foundation

struct IconCatalog: Sendable {
    private struct Entry: Decodable {
        struct Executable: Decodable {
            let name: String
            let os: String
            let isLauncher: Bool?
        }
        struct SKU: Decodable {
            let distributor: String
            let id: String
        }
        let id: String
        let name: String
        let iconHash: String?
        let aliases: [String]?
        let executables: [Executable]?
        let thirdPartySkus: [SKU]?
    }

    private enum Key: Hashable {
        case steam(String)
        case name(String)
        case alias(String)
    }

    private struct Match {
        let id: String
        let title: String
        let image: String?
    }

    private var executables: [String: Match] = [:]
    private var launchers: Set<String> = []
    private var icons: [Key: String] = [:]
    private var ambiguous: Set<Key> = []

    private static func iconURL(id: String, hash: String) -> String {
        "https://cdn.discordapp.com/app-icons/\(id)/\(hash).png?size=512"
    }

    init(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        var ambiguousFiles = Set<String>()
        for entry in try decoder.decode([Entry].self, from: data) {
            guard UInt64(entry.id) != nil, !entry.name.isEmpty else { continue }
            let image = entry.iconHash.flatMap { hash in
                hash.count == 32 && hash.allSatisfy(\.isHexDigit)
                    ? Self.iconURL(id: entry.id, hash: hash) : nil
            }
            for exe in entry.executables ?? [] where exe.os == "win32" {
                let path = exe.name.replacingOccurrences(of: "\\", with: "/")
                guard let file = path.split(separator: "/").last?.lowercased() else { continue }
                if exe.isLauncher == true {
                    launchers.insert(file)
                    executables.removeValue(forKey: file)
                    continue
                }
                guard !launchers.contains(file), !ambiguousFiles.contains(file) else { continue }
                if let previous = executables[file], previous.id != entry.id {
                    executables.removeValue(forKey: file)
                    ambiguousFiles.insert(file)
                    continue
                }
                executables[file] = Match(id: entry.id, title: entry.name, image: image)
            }
            guard let url = image else { continue }
            for sku in entry.thirdPartySkus ?? [] where sku.distributor == "steam" {
                register(.steam(sku.id), url)
            }
            let name = Self.normalize(entry.name)
            if !name.isEmpty { register(.name(name), url) }
            for alias in entry.aliases ?? [] {
                let key = Self.normalize(alias)
                if !key.isEmpty { register(.alias(key), url) }
            }
        }
        guard !icons.isEmpty || !executables.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
    }

    private static func normalize(_ title: String) -> String {
        title.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private mutating func register(_ key: Key, _ url: String) {
        guard !ambiguous.contains(key) else { return }
        if let existing = icons[key], existing != url {
            icons.removeValue(forKey: key)
            ambiguous.insert(key)
        } else {
            icons[key] = url
        }
    }

    func isLauncher(_ executable: String) -> Bool {
        launchers.contains(executable.lowercased())
    }

    func title(for executable: String) -> String? {
        executables[executable.lowercased()]?.title
    }

    func image(for game: DetectedGame) -> String? {
        if let id = game.steamID, let icon = icons[.steam(id)] { return icon }
        for title in [game.originalTitle, game.title] {
            let name = Self.normalize(title)
            if let icon = icons[.name(name)] ?? icons[.alias(name)] { return icon }
        }
        return executables[game.executable.lowercased()]?.image
    }

    static let lifetime: TimeInterval = 7 * 24 * 60 * 60
    private static let cache = URL.cachesDirectory
        .appendingPathComponent(Bundle.main.bundleIdentifier ?? ProcessInfo.processInfo.processName)
        .appendingPathComponent("icons.json")

    static func cached() -> (IconCatalog, Date)? {
        guard
            let date = try? cache.resourceValues(forKeys: [.contentModificationDateKey])
                .contentModificationDate,
            let data = try? Data(contentsOf: cache),
            let catalog = try? IconCatalog(data: data)
        else { return nil }
        return (catalog, date)
    }

    static func download() async throws -> IconCatalog {
        let url = URL(string: "https://discord.com/api/v10/applications/detectable")!
        let request = URLRequest(url: url, timeoutInterval: 30)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let catalog = try IconCatalog(data: data)
        try? FileManager.default.createDirectory(
            at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: cache, options: .atomic)
        return catalog
    }
}
