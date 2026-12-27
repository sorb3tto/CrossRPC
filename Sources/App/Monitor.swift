//
//  Monitor.swift
//  CrossRPC
//
//  Created by cranci on 23/12/2026.
//

import Foundation

actor Monitor {
    private let rpc = Discord()
    private var games = Games()
    private var lastScan = Date.distantPast
    private var currentTitle: String?
    private var startedAt = 0
    private var nextCatalogRefresh: Date? = .distantPast

    private func refreshCatalogIfNeeded() {
        guard let due = nextCatalogRefresh, Date() >= due else { return }
        nextCatalogRefresh = nil
        Task {
            if games.catalog == nil, let (cached, date) = IconCatalog.cached() {
                games.catalog = cached
                let expiry = date.addingTimeInterval(IconCatalog.lifetime)
                if expiry > Date() {
                    nextCatalogRefresh = expiry
                    return
                }
            }
            do {
                games.catalog = try await IconCatalog.download()
                nextCatalogRefresh = Date().addingTimeInterval(IconCatalog.lifetime)
            } catch {
                nextCatalogRefresh = Date().addingTimeInterval(15 * 60)
            }
        }
    }

    func tick(_ preferences: Preferences) -> ActivityStatus {
        if Date().timeIntervalSince(lastScan) > 60 {
            games.refresh()
            lastScan = Date()
        }

        if preferences.canShare { refreshCatalogIfNeeded() }
        let active: DetectedGame?
        do {
            active = try games.activeGame(custom: preferences.gameNames)
        } catch {
            rpc.clearAndDisconnect()
            return ActivityStatus(
                title: "Detection unavailable", state: .failure("Couldn’t read running processes"))
        }

        if currentTitle != active?.title {
            currentTitle = active?.title
            startedAt = Int(Date().timeIntervalSince1970)
        }

        let title = currentTitle ?? "Waiting for a game"
        guard preferences.canShare else {
            rpc.clearAndDisconnect()
            return ActivityStatus(title: title, state: preferences.isPaused ? .paused : .disabled)
        }
        let image = active.flatMap { game in
            preferences.icon(for: game.executable)
                ?? games.catalog?.image(for: game)
                ?? games.steam.image(for: game.originalTitle)
                ?? games.steam.image(for: game.title)
        }
        do {
            try rpc.update(
                id: preferences.applicationID, game: currentTitle, since: startedAt, image: image,
                details: preferences.details)
            return ActivityStatus(title: title, state: currentTitle == nil ? .connected : .sharing)
        } catch {
            return ActivityStatus(title: title, state: .failure(error.localizedDescription))
        }
    }
}
