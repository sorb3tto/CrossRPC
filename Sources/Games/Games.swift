//
//  Games.swift
//  CrossRPC
//
//  Created by cranci on 22/12/2026.
//

import Foundation

struct DetectedGame: Sendable {
    let title: String
    let originalTitle: String
    let executable: String
    let steamID: String?
}

struct Games {
    private static let bundleID = "com.codeweavers.CrossOver"
    var catalog: IconCatalog?
    var steam = SteamLibrary()

    mutating func refresh(
        support: URL = URL.applicationSupportDirectory.appendingPathComponent("CrossOver"),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bottleDir: String? = UserDefaults.standard.persistentDomain(forName: Games.bundleID)?["BottleDir"] as? String
    ) {
        var roots = [support.appendingPathComponent("Bottles")]
        if let bottleDir, let url = Self.bottleRoot(bottleDir) {
            roots.append(url)
        }

        let config = support.appendingPathComponent("CrossOver.conf")
        let path = environment["CX_BOTTLE_PATH"].flatMap { $0.isEmpty ? nil : $0 }
            ?? Self.bottlePath(in: config)
        for directory in path.split(separator: ":") {
            if let url = Self.bottleRoot(String(directory)) { roots.append(url) }
        }
        steam.refresh(roots: roots)
    }

    private static func bottleRoot(_ path: String) -> URL? {
        let expanded = (path as NSString).expandingTildeInPath
        guard expanded.hasPrefix("/") else { return nil }
        return URL(fileURLWithPath: expanded, isDirectory: true)
    }

    private static func bottlePath(in file: URL) -> String {
        guard let config = try? String(contentsOf: file, encoding: .utf8) else { return "" }
        var inCrossOver = false
        for line in config.split(whereSeparator: \.isNewline) {
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("[") {
                inCrossOver = text.lowercased() == "[crossover]"
            } else if inCrossOver, let match = text.firstMatch(of: /(?i)^"BottlePath"\s*=\s*"([^"]*)"/) {
                return String(match.1)
            }
        }
        return ""
    }

    func detect(_ command: String, custom: [String: String]) -> DetectedGame? {
        let path = command.replacingOccurrences(of: "\\", with: "/")
        let lower = path.lowercased()
        let shortcut = ".app/contents/macos/menu helper"
        let name: String
        if lower.hasSuffix(".exe") {
            guard !lower.contains("/windows/"), !lower.contains("/lib/wine/") else { return nil }
            name = String((path.split(separator: "/").last ?? "").dropLast(4))
        } else if lower.hasSuffix(shortcut) {
            let app = URL(fileURLWithPath: path).deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            guard
                lower.contains("/applications/crossover/")
                    || Bundle(url: app)?.object(forInfoDictionaryKey: "CXHelperAppBottleName") != nil
            else { return nil }
            name = app.deletingPathExtension().lastPathComponent
        } else {
            return nil
        }

        guard !name.isEmpty else { return nil }
        let key = name.lowercased()
        let override = custom[key]
        guard override != "" else { return nil }
        let detected = gameName(for: name, key: key, path: path)
        guard let title = override ?? detected else { return nil }
        let original = detected ?? title
        return DetectedGame(
            title: title, originalTitle: original, executable: name + ".exe",
            steamID: steam.appIDs[original.lowercased()])
    }

    private func gameName(for name: String, key: String, path: String) -> String? {
        let match = catalog?.lookup(executable: name + ".exe")
        guard match?.isLauncher != true else { return nil }
        let knownTitle = match?.title
        if knownTitle == nil {
            let role = /(?i)(helper|launcher|anticheat|updater|bootstrap|crashreport(client|er)?)(32|64)?$/
            let installer = /(?i)^(setup|install|uninstall|unins[0-9]+|dxsetup|vcredist.*)$/
            guard !key.contains(role), !key.contains(installer) else { return nil }
        }

        if let range = path.range(of: "/steamapps/common/", options: .caseInsensitive),
            let folder = path[range.upperBound...].split(separator: "/").dropLast().first
        {
            return steam.titles[folder.lowercased()] ?? knownTitle ?? String(folder)
        }
        if let title = steam.titles[key] ?? knownTitle { return title }

        let inGamesFolder = path.split(separator: "/").dropLast().contains { component in
            let folder = component.lowercased()
            return folder == "games" || folder.hasSuffix(" games")
        }
        guard inGamesFolder else { return nil }
        return name.replacing(/(?i)-win(32|64)-shipping$/, with: "")
            .replacingOccurrences(of: "_", with: " ")
    }

    func activeGame(custom: [String: String]) throws -> DetectedGame? {
        let ps = Process()
        let output = Pipe()
        ps.executableURL = URL(fileURLWithPath: "/bin/ps")
        ps.arguments = ["-ww", "-U", String(getuid()), "-o", "pid=,comm="]
        ps.standardOutput = output
        try ps.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        ps.waitUntilExit()
        guard ps.terminationStatus == 0 else { throw CocoaError(.fileReadUnknown) }
        return activeGame(
            in: String(decoding: data, as: UTF8.self), custom: custom, isCrossOver: Self.isCrossOverProcess)
    }

    func activeGame(in output: String, custom: [String: String], isCrossOver: (Int32) -> Bool)
        -> DetectedGame?
    {
        for row in output.split(separator: "\n").reversed() {
            let parts = row.trimmingCharacters(in: .whitespaces).split(separator: " ", maxSplits: 1)
            guard parts.count == 2, let pid = Int32(parts[0]) else { continue }
            let command = parts[1].trimmingCharacters(in: .whitespaces)
            guard let game = detect(command, custom: custom) else { continue }
            if command.suffix(4).lowercased() == ".exe" && !isCrossOver(pid) { continue }
            return game
        }
        return nil
    }

    private static func isCrossOverProcess(_ pid: Int32) -> Bool {
        var buffer = [UInt8](repeating: 0, count: 4 * Int(MAXPATHLEN))
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return false }
        let loader = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        return isCrossOverLoader(loader)
    }

    static func isCrossOverLoader(_ path: String) -> Bool {
        let url = URL(fileURLWithPath: path)
        let directory = url.deletingLastPathComponent()
        guard directory.lastPathComponent.hasPrefix("winetemp-") else {
            return belongsToCrossOver(url)
        }
        let runtime = directory.appendingPathComponent("ntdll.so")
        guard let target = try? FileManager.default.destinationOfSymbolicLink(atPath: runtime.path) else {
            return url.lastPathComponent.lowercased() == "wineloader"
        }
        return belongsToCrossOver(URL(fileURLWithPath: target, relativeTo: directory))
    }

    private static func belongsToCrossOver(_ url: URL) -> Bool {
        var parent = url.deletingLastPathComponent()
        while parent.path != "/" {
            if parent.pathExtension.lowercased() == "app" {
                if let identifier = Bundle(url: parent)?.bundleIdentifier { return identifier == bundleID }
                return parent.lastPathComponent.lowercased() == "crossover.app"
            }
            parent.deleteLastPathComponent()
        }
        return false
    }
}
