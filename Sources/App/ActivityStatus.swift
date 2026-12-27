//
//  ActivityStatus.swift
//  CrossRPC
//
//  Created by cranci on 26/12/2026.
//

import Foundation

struct ActivityStatus: Sendable {
    enum State: Equatable {
        case checking
        case disabled
        case paused
        case connected
        case sharing
        case failure(String)
    }

    let title: String
    let state: State

    var isSharing: Bool { state == .sharing }

    var detail: String {
        switch state {
        case .checking: return ""
        case .disabled: return "Set up Discord to start sharing"
        case .paused: return "Sharing paused"
        case .connected: return "Discord connected"
        case .sharing: return "Sharing on Discord"
        case .failure(let message): return message
        }
    }
}
