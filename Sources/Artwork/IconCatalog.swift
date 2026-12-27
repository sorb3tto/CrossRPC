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

        var iconURL: String? {
            guard let hash = iconHash, hash.count == 32, hash.allSatisfy(\.isHexDigit) else { return nil }
            return "https://cdn.discordapp.com/app-icons/\(id)/\(hash).png?size=512"
        }
    }

    private enum Key: Hashable {
        case executable(String)
        case steam(String)
        case name(String)
        case alias(String)
    }

    private struct Match {
        let id: String
        let title: String
        let image: String?
    }

    private let matches: [Key: Match]
    private let launchers: Set<String>

    init(data: Data) throws {
        var matches: [Key: Match] = [:]
        var launchers = Set<String>()
        var ambiguous = Set<Key>()

        func register(_ key: Key, _ match: Match) {
            guard !ambiguous.contains(key) else { return }
            guard let previous = matches.updateValue(match, forKey: key) else { return }
            let conflict =
                switch key {
                case .executable: previous.id != match.id
                default: previous.image != match.image
                }
            guard conflict else { return }
            matches.removeValue(forKey: key)
            ambiguous.insert(key)
        }

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        for entry in try decoder.decode([Entry].self, from: data) {
            guard UInt64(entry.id) != nil, !entry.name.isEmpty else { continue }
            let match = Match(id: entry.id, title: entry.name, image: entry.iconURL)
            for exe in entry.executables ?? [] where exe.os == "win32" {
                let path = exe.name.replacingOccurrences(of: "\\", with: "/")
                guard let file = path.split(separator: "/").last?.lowercased() else { continue }
                if exe.isLauncher == true {
                    launchers.insert(file)
                } else {
                    register(.executable(file), match)
                }
            }
            guard match.image != nil else { continue }
            for sku in entry.thirdPartySkus ?? [] where sku.distributor == "steam" {
                register(.steam(sku.id), match)
            }
            let name = Self.normalize(entry.name)
            if !name.isEmpty { register(.name(name), match) }
            for alias in entry.aliases ?? [] {
                let key = Self.normalize(alias)
                if !key.isEmpty { register(.alias(key), match) }
            }
        }
        for file in launchers { matches.removeValue(forKey: .executable(file)) }
        guard !matches.isEmpty else { throw CocoaError(.fileReadCorruptFile) }
        self.matches = matches
        self.launchers = launchers
    }

    private static func normalize(_ title: String) -> String {
        title.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    func lookup(executable: String) -> (isLauncher: Bool, title: String?) {
        let file = executable.lowercased()
        return (launchers.contains(file), matches[.executable(file)]?.title)
    }

    func image(for game: DetectedGame) -> String? {
        if let id = game.steamID, let icon = matches[.steam(id)]?.image { return icon }
        for title in [game.originalTitle, game.title] {
            let name = Self.normalize(title)
            if let icon = matches[.name(name)]?.image ?? matches[.alias(name)]?.image { return icon }
        }
        return matches[.executable(game.executable.lowercased())]?.image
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
