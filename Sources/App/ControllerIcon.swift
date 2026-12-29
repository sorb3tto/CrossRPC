//
//  ControllerIcon.swift
//  CrossRPC
//
//  Created by cranci on 26/12/2026.
//

import AppKit

@MainActor
enum ControllerIcon {
    static let symbol = "gamecontroller.fill"
    static let active = render(color: .systemOrange)
    static let idle = NSImage(systemSymbolName: symbol, accessibilityDescription: "CrossRPC")

    private static func render(color: NSColor) -> NSImage? {
        guard let controller = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        else { return nil }

        let size = NSSize(width: 19, height: 19 * controller.size.height / controller.size.width)
        let icon = NSImage(size: size, flipped: false) { rect in
            controller.draw(in: rect)
            color.setFill()
            rect.fill(using: .sourceIn)
            return true
        }
        icon.isTemplate = false
        icon.accessibilityDescription = "CrossRPC"
        return icon
    }
}
