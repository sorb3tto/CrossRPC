//
//  SettingsWindow.swift
//  CrossRPC
//
//  Created by cranci on 24/12/2026.
//

import AppKit
import SwiftUI

@MainActor
final class SettingsWindow {
    var onChange: (() -> Void)?
    private let activity = ActivityPreview()
    private lazy var window: NSWindow = {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 545),
            styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        window.title = "CrossRPC Settings"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 510, height: 380)
        window.center()
        window.setFrameAutosaveName("CrossRPC Settings")
        return window
    }()

    func update(_ status: ActivityStatus, preferences: Preferences) {
        activity.status = status
        activity.sharingEnabled = !preferences.isPaused
    }

    func show() {
        if !window.isVisible {
            let preferences = Preferences()
            activity.sharingEnabled = !preferences.isPaused
            let view = SettingsView(activity: activity, preferences: preferences) { [weak self] enabled in
                Preferences.setSharing(enabled)
                self?.onChange?()
            } close: { [weak self] saved in
                self?.window.close()
                if saved { self?.onChange?() }
            }
            let host = NSHostingView(rootView: view)
            host.sizingOptions = []
            window.contentView = host
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

@MainActor
final class ActivityPreview: ObservableObject {
    @Published var status = ActivityStatus(title: "Looking for games…", state: .checking)
    @Published var sharingEnabled = true
}
