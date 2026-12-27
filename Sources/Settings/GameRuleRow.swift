//
//  GameRuleRow.swift
//  CrossRPC
//
//  Created by cranci on 26/12/2026.
//

import SwiftUI

struct GameRuleRow: View {
    @Binding var rule: GameRule
    @FocusState.Binding var focusedRule: UUID?
    let remove: () -> Void

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 10) {
                TextField("Executable", text: $rule.executable, prompt: Text("game.exe"))
                    .labelsHidden()
                    .focused($focusedRule, equals: rule.id)
                TextField(
                    "Display name", text: $rule.title,
                    prompt: Text(rule.hidden ? "Hidden" : "Automatic title")
                )
                .labelsHidden()
                .disabled(rule.hidden)
                Toggle("Hide", isOn: $rule.hidden).toggleStyle(.checkbox).fixedSize()
                Button(role: .destructive, action: remove) {
                    Image(systemName: "minus.circle").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Remove override")
                .accessibilityLabel("Remove override for \(rule.executable)")
            }
            HStack(spacing: 8) {
                Label("Icon", systemImage: "photo").foregroundStyle(.secondary).fixedSize()
                TextField(
                    "Icon URL", text: $rule.iconURL,
                    prompt: Text("HTTPS image URL")
                )
                .labelsHidden()
                .autocorrectionDisabled()
                IconPicker(url: $rule.iconURL)
                if !rule.iconURL.isEmpty {
                    Button("Reset") { rule.iconURL = "" }
                        .buttonStyle(.link)
                        .help("Use automatic icon lookup")
                }
            }
            .disabled(rule.hidden)
        }
        .padding(.vertical, 3)
        .textFieldStyle(.roundedBorder)
    }
}
