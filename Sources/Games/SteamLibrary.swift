//
//  SteamLibrary.swift
//  CrossRPC
//

import Foundation

struct SteamLibrary {
    private(set) var titles: [String: String] = [:]
    private(set) var appIDs: [String: String] = [:]

    func image(for title: String) -> String? {
        guard let id = appIDs[title.lowercased()] else { return nil }
        return "https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/\(id)/logo.png"
    }

    private static func children(_ url: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: nil,
            options: .skipsHiddenFiles)) ?? []
    }

    mutating func refresh(roots: [URL]) {
        titles.removeAll()
        appIDs.removeAll()
        let bottles = Set(roots.flatMap(Self.children))
        let libraries = Set(bottles.flatMap(Self.libraries))
        for library in libraries.sorted(by: { $0.path < $1.path }) {
            readManifests(in: library)
        }
    }

    private static func libraries(in bottle: URL) -> Set<URL> {
        var installs = Set(
            ["Program Files (x86)", "Program Files"].map {
                bottle.appendingPathComponent("drive_c/\($0)/Steam")
            })
        let registry = bottle.appendingPathComponent("user.reg")
        if let data = try? String(contentsOf: registry, encoding: .utf8) {
            for match in data.matches(of: /(?i)"SteamPath"\s*=\s*"([^"]+)"/) {
                if let url = resolve(String(match.1), in: bottle) { installs.insert(url) }
            }
        }

        var libraries = Set<URL>()
        for install in installs {
            let apps = install.appendingPathComponent("steamapps")
            libraries.insert(apps.resolvingSymlinksInPath())
            for directory in [apps, install.appendingPathComponent("config")] {
                let file = directory.appendingPathComponent("libraryfolders.vdf")
                guard let data = try? String(contentsOf: file, encoding: .utf8) else { continue }
                for match in data.matches(of: /(?i)"path"\s*"([^"]+)"/) {
                    if let root = resolve(String(match.1), in: bottle) {
                        libraries.insert(root.appendingPathComponent("steamapps").resolvingSymlinksInPath())
                    }
                }
            }
        }
        return libraries
    }

    private static func resolve(_ path: String, in bottle: URL) -> URL? {
        let path = path.replacingOccurrences(of: "\\", with: "/")
        let parts = path.split(separator: "/")
        guard let drive = parts.first?.lowercased(), drive.count == 2, drive.last == ":",
            drive.first?.isLetter == true, !parts.contains("..")
        else { return nil }
        let root = drive == "c:" ? "drive_c" : "dosdevices/\(drive)"
        return parts.dropFirst().reduce(bottle.appendingPathComponent(root)) {
            $0.appendingPathComponent(String($1))
        }
    }

    private mutating func readManifests(in directory: URL) {
        for file in Self.children(directory) {
            guard file.lastPathComponent.lowercased().hasPrefix("appmanifest_"),
                file.pathExtension.lowercased() == "acf",
                let data = try? String(contentsOf: file, encoding: .utf8)
            else { continue }
            addManifest(data)
        }
    }

    mutating func addManifest(_ data: String) {
        var fields = [String: String]()
        for match in data.matches(of: /(?i)"(appid|name|installdir)"\s*"([^"]*)"/) {
            let key = match.1.lowercased()
            if fields[key] == nil { fields[key] = String(match.2) }
        }
        guard let folder = fields["installdir"], !folder.isEmpty,
            let name = fields["name"], !name.isEmpty
        else { return }
        titles[folder.lowercased()] = name
        if let id = fields["appid"], UInt32(id) != nil {
            appIDs[name.lowercased()] = id
        }
    }
}
