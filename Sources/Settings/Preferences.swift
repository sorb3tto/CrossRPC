//
//  Preferences.swift
//  CrossRPC
//
//  Created by cranci on 23/12/2026.
//

import Foundation

struct GameRule: Identifiable, Equatable {
    let id = UUID()
    var executable = ""
    var title = ""
    var hidden = false
    var iconURL = ""

    func validatedExecutable(row: Int) throws -> String {
        let key = executable.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard key.hasSuffix(".exe"), key.count > 4, !key.contains("/"), !key.contains("\\") else {
            throw Preferences.ValidationError.invalidExecutable(row)
        }
        return key
    }

    func validatedIcon(row: Int) throws -> String? {
        let value = iconURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        guard let url = URL(string: value, encodingInvalidCharacters: false),
            url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty,
            url.user == nil, url.password == nil
        else { throw Preferences.ValidationError.invalidIcon(row) }
        return url.absoluteString
    }
}

struct Preferences: Sendable, Equatable {
    static let defaultDetails = "CrossOver"
    let details: String
    let applicationID: String
    let isPaused: Bool
    let gameNames: [String: String]

    private let icons: [String: String]

    var canShare: Bool { !isPaused && !applicationID.isEmpty }

    func icon(for executable: String) -> String? {
        icons[executable.lowercased()]
    }

    init(defaults: UserDefaults = .standard) {
        details = defaults.string(forKey: "details") ?? Self.defaultDetails
        applicationID = defaults.string(forKey: "id") ?? ""
        isPaused = defaults.bool(forKey: "paused")
        icons = defaults.dictionary(forKey: "gameIcons") as? [String: String] ?? [:]
        gameNames = defaults.dictionary(forKey: "games") as? [String: String] ?? [:]
    }

    var rules: [GameRule] {
        let executables = Set(gameNames.keys.map { $0 + ".exe" }).union(icons.keys)
        return executables.sorted().map { executable in
            let title = gameNames[String(executable.dropLast(4))]
            return GameRule(
                executable: executable, title: title ?? "", hidden: title == "",
                iconURL: icons[executable] ?? "")
        }
    }

    enum ValidationError: LocalizedError {
        case invalidID
        case invalidExecutable(Int)
        case invalidIcon(Int)
        case duplicate(Int)

        var errorDescription: String? {
            switch self {
            case .invalidID: return "Enter a numeric Discord Application ID."
            case .invalidExecutable(let row): return "Enter an executable such as game.exe in row \(row)."
            case .invalidIcon(let row): return "Use a public HTTPS image URL in row \(row)."
            case .duplicate(let row): return "The executable in row \(row) is already listed."
            }
        }
    }

    static func setSharing(_ enabled: Bool, defaults: UserDefaults = .standard) {
        defaults.set(!enabled, forKey: "paused")
    }

    static func toggleSharing(defaults: UserDefaults = .standard) {
        setSharing(defaults.bool(forKey: "paused"), defaults: defaults)
    }

    static func save(
        applicationID: String, rules: [GameRule], details: String = defaultDetails,
        defaults: UserDefaults = .standard
    ) throws {
        let id = applicationID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard id.isEmpty || ((15...20).contains(id.count) && UInt64(id) != nil && id.allSatisfy(\.isNumber))
        else { throw ValidationError.invalidID }

        var icons: [String: String] = [:]
        var seen = Set<String>()
        var names: [String: String] = [:]
        for (index, rule) in rules.enumerated() {
            let row = index + 1
            let key = try rule.validatedExecutable(row: row)
            guard seen.insert(key).inserted else { throw ValidationError.duplicate(row) }
            icons[key] = try rule.validatedIcon(row: row)
            let title = rule.title.trimmingCharacters(in: .whitespacesAndNewlines)
            if rule.hidden || !title.isEmpty {
                names[String(key.dropLast(4))] = rule.hidden ? "" : title
            }
        }

        let trimmed = details.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(String(trimmed.prefix(Discord.activityTextLimit)), forKey: "details")
        defaults.set(icons, forKey: "gameIcons")
        defaults.set(id, forKey: "id")
        defaults.set(names, forKey: "games")
    }
}
