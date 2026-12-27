//
//  AppDelegate.swift
//  CrossRPC
//
//  Created by cranci on 26/12/2026.
//

import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let gameItem = NSMenuItem()
    private let connectionItem = NSMenuItem()
    private let pauseItem = NSMenuItem()
    private let settings = SettingsWindow()
    private let monitor = Monitor()
    private var pendingRefresh: Preferences?

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        installStatusMenu()
        settings.onChange = { [weak self] in self?.refresh() }

        let preferences = Preferences()
        refresh(preferences)
        Timer.scheduledTimer(
            timeInterval: 4, target: self, selector: #selector(timerFired(_:)), userInfo: nil,
            repeats: true)
        if preferences.applicationID.isEmpty { showSettings() }
    }

    private func addAppCommands(to menu: NSMenu) {
        let settingsItem = menu.addItem(
            withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit CrossRPC", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
        )
    }

    private func installStatusMenu() {
        let menu = NSMenu()
        gameItem.title = "Looking for games…"
        pauseItem.action = #selector(toggleSharing)
        pauseItem.target = self

        menu.addItem(gameItem)
        menu.addItem(connectionItem)
        menu.addItem(.separator())
        menu.addItem(pauseItem)
        addAppCommands(to: menu)

        statusItem.menu = menu
        statusItem.button?.image = ControllerIcon.idle
    }

    private func installMainMenu() {
        let bar = NSMenu()
        let application = NSMenu(title: "CrossRPC")
        addAppCommands(to: application)

        let edit = NSMenu(title: "Edit")
        for (title, action, key) in [
            ("Undo", "undo:", "z"), ("Redo", "redo:", "Z"), ("Cut", "cut:", "x"),
            ("Copy", "copy:", "c"), ("Paste", "paste:", "v"), ("Select All", "selectAll:", "a"),
        ] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        let window = NSMenu(title: "Window")
        window.addItem(
            withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        for menu in [application, edit, window] {
            let item = NSMenuItem()
            item.submenu = menu
            bar.addItem(item)
        }
        NSApp.mainMenu = bar
    }

    @objc private func showSettings() {
        settings.show()
    }

    @objc private func toggleSharing() {
        Preferences.toggleSharing()
        refresh()
    }

    @objc private func timerFired(_ timer: Timer) {
        refresh()
    }

    private func refresh(_ preferences: Preferences = Preferences()) {
        pauseItem.title = preferences.isPaused ? "Resume Sharing" : "Pause Sharing"
        if !preferences.canShare { statusItem.button?.image = ControllerIcon.idle }

        if pendingRefresh == nil {
            Task { await processRefreshes() }
        }
        pendingRefresh = preferences
    }

    private func processRefreshes() async {
        while let next = pendingRefresh {
            let result = await monitor.tick(next)
            guard pendingRefresh == next else { continue }
            pendingRefresh = nil
            display(result, preferences: next)
        }
    }

    private func display(_ status: ActivityStatus, preferences: Preferences) {
        gameItem.title = status.title
        connectionItem.title = status.detail
        statusItem.button?.image = status.isSharing ? ControllerIcon.active : ControllerIcon.idle
        statusItem.button?.toolTip = "\(status.title) • \(status.detail)"
        settings.update(status, preferences: preferences)
    }
}
