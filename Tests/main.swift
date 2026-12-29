//
//  main.swift
//  CrossRPC
//
//  Created by cranci on 23/12/2026.
//

import Foundation

func testPreferences() throws {
    let suite = "CrossRPCTests." + UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let id = "123456789012345678"
    precondition(!Preferences(defaults: defaults).canShare)
    let longDetails = String(repeating: "a", count: 140)
    try Preferences.save(
        applicationID: id, rules: [], details: "  " + longDetails, defaults: defaults)
    precondition(Preferences(defaults: defaults).details.count == 128)
    let visible = GameRule(executable: " Demo.EXE ", title: "A = B")
    let hidden = GameRule(executable: "hide.exe", hidden: true)
    try Preferences.save(
        applicationID: id, rules: [visible, hidden], details: " Custom ", defaults: defaults)
    Preferences.toggleSharing(defaults: defaults)
    let saved = Preferences(defaults: defaults)
    precondition(saved.details == "Custom")
    precondition(saved.isPaused && saved.applicationID == id && !saved.canShare)
    Preferences.setSharing(true, defaults: defaults)
    Preferences.setSharing(true, defaults: defaults)
    precondition(Preferences(defaults: defaults).canShare)
    precondition(saved.gameNames == ["demo": "A = B", "hide": ""])
    precondition(saved.rules.map(\.executable) == ["demo.exe", "hide.exe"])
    precondition(saved.rules.map(\.hidden) == [false, true])

    do {
        try Preferences.save(applicationID: "", rules: [visible, GameRule()], defaults: defaults)
        preconditionFailure("Accepted an invalid executable")
    } catch Preferences.ValidationError.invalidExecutable(2) {}
    do {
        try Preferences.save(
            applicationID: "", rules: [visible, GameRule(executable: "demo.exe", hidden: true)],
            defaults: defaults)
        preconditionFailure("Accepted duplicate executable")
    } catch Preferences.ValidationError.duplicate(2) {}
    let url = "https://example.com/custom.png"
    var custom = GameRule(executable: "Test.exe", iconURL: url)
    try Preferences.save(applicationID: id, rules: [custom], defaults: defaults)
    let iconOnly = Preferences(defaults: defaults)
    precondition(iconOnly.icon(for: "TEST.EXE") == url)
    precondition(iconOnly.gameNames.isEmpty && !iconOnly.rules[0].hidden)
    precondition(iconOnly.rules[0].iconURL == url)
    for invalid in [
        "file:///tmp/icon.png", "http://example.com/image.png", "https://user:pass@example.com/icon",
        "invalid",
    ] {
        custom.iconURL = invalid
        do {
            try Preferences.save(applicationID: "", rules: [custom], defaults: defaults)
            preconditionFailure("Accepted an invalid icon")
        } catch Preferences.ValidationError.invalidIcon(1) {}
        precondition(Preferences(defaults: defaults).icon(for: "test.exe") == url)
    }
    custom.iconURL = ""
    try Preferences.save(applicationID: id, rules: [custom], defaults: defaults)
    precondition(Preferences(defaults: defaults).rules.isEmpty)
    custom.title = "My Game"
    custom.iconURL = url
    try Preferences.save(applicationID: id, rules: [custom], defaults: defaults)
    precondition(Preferences(defaults: defaults).rules.first?.title == "My Game")
    try Preferences.save(applicationID: id, rules: [], defaults: defaults)
    precondition(Preferences(defaults: defaults).icon(for: "test.exe") == nil)
    do {
        try Preferences.save(applicationID: "invalid", rules: [], defaults: defaults)
        preconditionFailure("Accepted an invalid application ID")
    } catch Preferences.ValidationError.invalidID {}
    precondition(Preferences(defaults: defaults).applicationID == id)
}

func testBottleScan() throws {
    let files = FileManager.default
    let root = files.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let support = root.appendingPathComponent("Library/Application Support/CrossOver")
    let moved = root.appendingPathComponent("Game Test")
    let library = support.appendingPathComponent("Bottles/Games/drive_c/Program Files (x86)/Steam/steamapps")
    try files.createDirectory(at: library, withIntermediateDirectories: true)
    defer { try? files.removeItem(at: root) }

    let manifest = """
        "appid" "123"
        "name" "Test Game"
        "installdir" "MyGame"
        """
    try manifest.write(
        to: library.appendingPathComponent("appmanifest_123.acf"), atomically: true, encoding: .utf8)
    let bottle = moved.appendingPathComponent("Custom")
    let steam = bottle.appendingPathComponent("drive_c/Custom Store/steamapps")
    let drives = bottle.appendingPathComponent("dosdevices")
    let external = root.appendingPathComponent("External")
    let apps = external.appendingPathComponent("My Library/steamapps")
    for directory in [steam, drives, apps] {
        try files.createDirectory(at: directory, withIntermediateDirectories: true)
    }
    try files.createSymbolicLink(
        at: drives.appendingPathComponent("d:"), withDestinationURL: external)
    try #""SteamPath"="C:\\Custom Store""#.write(
        to: bottle.appendingPathComponent("user.reg"), atomically: true, encoding: .utf8)
    try #""path" "D:\\My Library""#.write(
        to: steam.appendingPathComponent("libraryfolders.vdf"), atomically: true, encoding: .utf8)
    try #""AppID" "456" "Name" "External Game" "InstallDir" "ExternalGame""#.write(
        to: apps.appendingPathComponent("appmanifest_456.acf"), atomically: true, encoding: .utf8)
    let shortcut = root.appendingPathComponent("Moved/MyGame.app/Contents")
    try files.createDirectory(at: shortcut, withIntermediateDirectories: true)
    let plist = try PropertyListSerialization.data(
        fromPropertyList: ["CXHelperAppBottleName": "Custom"], format: .xml, options: 0)
    try plist.write(to: shortcut.appendingPathComponent("Info.plist"))
    var games = Games()
    let config = support.appendingPathComponent("CrossOver.conf")
    try """
        [Other]
        "BottlePath" = "\(moved.path)"
        [CrossOver]
        ;; "BottlePath" = "\(moved.path)"
        """.write(to: config, atomically: true, encoding: .utf8)
    games.refresh(support: support, environment: [:], bottleDir: nil)
    precondition(games.steam.titles == ["mygame": "Test Game"])
    games.refresh(support: support, environment: [:], bottleDir: moved.path)
    precondition(games.steam.titles["externalgame"] == "External Game")
    let paths = "\(root.path)/Missing::\(moved.path)"
    games.refresh(support: support, environment: ["CX_BOTTLE_PATH": paths], bottleDir: nil)
    precondition(games.steam.titles["externalgame"] == "External Game")
    try """
        [CrossOver]
        "BottlePath" = "\(paths)"
        """.write(to: config, atomically: true, encoding: .utf8)
    games.refresh(support: support, environment: [:], bottleDir: nil)
    precondition(
        games.detect(shortcut.path + "/MacOS/Menu Helper", custom: [:])?.title == "Test Game")
    precondition(games.steam.titles["externalgame"] == "External Game")
    precondition(games.steam.titles["mygame"] == "Test Game")
    precondition(games.steam.image(for: "Test Game")?.hasSuffix("/123/logo.png") == true)
    games.steam.refresh(roots: [])
    precondition(games.steam.titles.isEmpty && games.steam.image(for: "Test Game") == nil)
}

func testIconCatalog() throws {
    let fixture = """
        [
          {"id":"101","name":"First Game","icon_hash":"11111111111111111111111111111111",
           "aliases":["First!", "Shared"],"third_party_skus":[{"distributor":"steam","id":"123"}],
           "executables":[{"os":"win32","name":"bin/game.exe"},{"os":"win32","name":"first.exe"}]},
          {"id":"102","name":"Second","aliases":["Shared"],"icon_hash":"22222222222222222222222222222222",
           "executables":[{"os":"win32","name":"game.exe"},{"os":"win32","name":"start.exe","is_launcher":true}]},
          {"id":"103","name":"Third","aliases":["Shared"],"icon_hash":"33333333333333333333333333333333",
           "executables":[{"os":"win32","name":"game.exe"},{"os":"win32","name":"start.exe"}]},
          {"id":"104","name":"No Icon","executables":[{"os":"win32","name":"plain.exe"}]}
        ]
        """
    let catalog = try IconCatalog(data: Data(fixture.utf8))
    func lookup(_ name: String, _ executable: String = "") -> String? {
        catalog.image(
            for: DetectedGame(title: name, originalTitle: name, executable: executable, steamID: nil))
    }
    precondition(lookup("First-Game")?.contains("/101/") == true)
    precondition(lookup("Shared") == nil)
    precondition(catalog.lookup(executable: "PLAIN.EXE").title == "No Icon")
    precondition(lookup("No Icon", "plain.exe") == nil)
    precondition(lookup("FIRST") == lookup("First Game"))
    precondition(lookup("Unknown", "FIRST.EXE") == lookup("First Game"))
    precondition(lookup("Unknown", "game.exe") == nil)
    precondition(lookup("Unknown", "start.exe") == nil)
    var games = Games()
    games.catalog = catalog
    precondition(games.detect(#"D:\Custom\FIRST.exe"#, custom: [:])?.title == "First Game")
    precondition(games.detect(#"D:\Custom\FIRST.exe"#, custom: ["first": ""]) == nil)
    precondition(games.detect(#"D:\Custom\game.exe"#, custom: [:]) == nil)
    precondition(games.detect(#"C:\Games\start.exe"#, custom: [:]) == nil)
    precondition(games.detect(#"D:\Custom\start.exe"#, custom: [:]) == nil)
    games.steam.addManifest(
        "\"appid\" \"123\"\n\"name\" \"Localized Title\"\n\"installdir\" \"GameDir\"")
    let game = games.detect(
        #"C:\Steam\steamapps\common\GameDir\game.exe"#, custom: ["game": "Second"])
    precondition(game?.title == "Second")
    precondition(game.flatMap { catalog.image(for: $0) } == lookup("First Game"))
}

for state: ActivityStatus.State in [
    .checking, .connected, .disabled, .paused, .failure("Disconnected"), .sharing,
] {
    let status = ActivityStatus(title: "Test", state: state)
    precondition(status.isSharing == (state == .sharing))
}

try testIconCatalog()
try testBottleScan()
try testPreferences()

var games = Games()
games.steam.addManifest("\"name\" \"Test Game\"\n\"installdir\" \"TestDir\"")
precondition(
    games.detect(#"C:\Steam\steamapps\common\TestDir\bin\Play.exe"#, custom: [:])?.title == "Test Game")
precondition(games.detect(#"C:\Games\steamwebhelper.exe"#, custom: [:]) == nil)
precondition(games.detect(#"C:\Games\eldenring.exe"#, custom: ["eldenring": ""]) == nil)
precondition(
    games.detect(#"C:\Games\other.exe"#, custom: ["other": "Another Game"])?.title == "Another Game")
precondition(
    games.detect(
        "/Users/u/Applications/CrossOver/TestDir.app/Contents/MacOS/Menu Helper", custom: [:])?
        .title
        == "Test Game")
games.steam.addManifest("\"appid\" \"123\"\n\"name\" \"New Game\"\n\"installdir\" \"New\"")
precondition(games.steam.image(for: "New Game")?.hasSuffix("/123/logo.png") == true)
precondition(games.steam.image(for: "ELDEN RING") == nil)
precondition(games.detect(#"C:\Games\eldenring.exe"#, custom: [:])?.title == "eldenring")
precondition(
    games.detect(#"C:\Steam\steamapps\common\Folder\cs2.exe"#, custom: [:])?.title == "Folder")
let renamed = games.detect(
    "/Applications/CrossOver/TestDir.app/Contents/MacOS/Menu Helper", custom: ["testdir": "Custom"])
precondition(renamed?.title == "Custom" && renamed?.originalTitle == "Test Game")
precondition(renamed?.executable == "TestDir.exe")
precondition(games.detect(#"C:\Windows\cmd.exe"#, custom: ["cmd": "Ignore"]) == nil)
precondition(
    games.detect(#"C:\Games\Test_Game-Win64-Shipping.exe"#, custom: [:])?.title == "Test Game")

func testWineLoaderAliases() throws {
    let files = FileManager.default
    let directory = files.temporaryDirectory.appendingPathComponent("winetemp-" + UUID().uuidString)
    try files.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? files.removeItem(at: directory) }
    let alias = directory.appendingPathComponent("steamwebhelper.exe").path
    precondition(!Games.isCrossOverLoader(alias))
    precondition(Games.isCrossOverLoader(directory.appendingPathComponent("wineloader").path))
    try files.createSymbolicLink(
        atPath: directory.appendingPathComponent("ntdll.so").path,
        withDestinationPath:
            "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/lib/wine/x86_64-unix/ntdll.so")
    precondition(Games.isCrossOverLoader(alias))
    precondition(Games.isCrossOverLoader(directory.appendingPathComponent("wineloader").path))
}
try testWineLoaderAliases()

let processes = #"""
    32 C:\Games\First_Game.exe
    40 C:\Games\Second_Game.exe
    41 C:\Games\steamwebhelper.exe
    """#
let latest = games.activeGame(in: processes, custom: [:]) { _ in true }
precondition(latest?.title == "Second Game")
let filtered = games.activeGame(in: processes, custom: [:]) { $0 == 32 }
precondition(filtered?.title == "First Game")
let hidden = games.activeGame(in: processes, custom: ["second_game": ""]) { _ in true }
precondition(hidden?.title == "First Game")

if let argument = CommandLine.arguments.dropFirst().first {
    let rpc = Discord {
        try Discord.connectToDiscord(paths: [argument + "-missing", argument])
    }
    for title in ["New Game", "New Game", "Test Game", "Unknown", nil] {
        try rpc.update(
            id: "123456789012345678", game: title, since: 123,
            image: title.flatMap { games.steam.image(for: $0) })
    }
    try rpc.update(id: "123456789012345678", game: "Replay", since: 123)
    try rpc.update(id: "123456789012345678", game: "Replay", since: 456)
    try rpc.update(
        id: "123456789012345678", game: "Replay", since: 456, image: "https://example.com/icon.png")
    try rpc.update(id: "123456789012345678", game: "Replay", since: 456, details: "Custom")
    try rpc.update(id: "123456789012345678", game: "Replay", since: 456, details: "")
    rpc.clearAndDisconnect()
}
