//
//  SettingsView.swift
//  CrossRPC
//
//  Created by cranci on 24/12/2026.
//

import SwiftUI

typealias ViewState = SwiftUI.State

struct SettingsView: View {
    @ObservedObject var activity: ActivityPreview
    @ViewState private var applicationID: String
    @ViewState private var details: String
    @ViewState private var rules: [GameRule]
    @ViewState private var saveError: String?
    @FocusState private var focusedRule: UUID?
    private let setSharing: (Bool) -> Void
    private let close: (Bool) -> Void

    init(
        activity: ActivityPreview, preferences: Preferences, setSharing: @escaping (Bool) -> Void,
        close: @escaping (Bool) -> Void
    ) {
        self.activity = activity
        _applicationID = State(initialValue: preferences.applicationID)
        _details = State(initialValue: preferences.details)
        _rules = State(initialValue: preferences.rules)
        self.setSharing = setSharing
        self.close = close
    }

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    activitySection
                        .frame(height: 52)
                }
                discordSection
                gameSection
            }
            .formStyle(.grouped)
            Divider()
            HStack(spacing: 10) {
                if let error = saveError {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button("Cancel") { close(false) }.keyboardShortcut(.cancelAction)
                Button("Save", action: save).keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var sharing: Binding<Bool> {
        Binding(
            get: { activity.sharingEnabled },
            set: { enabled in
                activity.sharingEnabled = enabled
                setSharing(enabled)
            })
    }

    private var activitySection: some View {
        HStack(spacing: 12) {
            Image(systemName: ControllerIcon.symbol)
                .resizable().scaledToFit()
                .foregroundStyle(
                    activity.status.isSharing && activity.sharingEnabled
                        ? Color(nsColor: .systemOrange) : .primary
                )
                .frame(width: 44, height: 44)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(activity.status.title).font(.headline).lineLimit(1).truncationMode(.middle)
                Text(activity.status.detail)
                    .foregroundStyle(.secondary).font(.callout)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Text("Share activity").fixedSize().accessibilityHidden(true)
            Toggle("Share activity", isOn: sharing)
                .labelsHidden()
                .toggleStyle(.switch)
                .fixedSize()
                .help("Pause or resume sharing")
        }
    }

    private var discordSection: some View {
        Section {
            TextField("Application ID", text: $applicationID)
                .monospacedDigit()
                .onChange(of: applicationID) { saveError = nil }
            TextField("Activity details", text: $details, prompt: Text("Optional"))
                .onChange(of: details) { details = String(details.prefix(Discord.activityTextLimit)) }
            if let url = URL(string: "https://discord.com/developers/applications") {
                Link("Discord Developer Portal", destination: url)
            }
        } header: {
            Text("Discord")
        } footer: {
            Text(
                applicationID.isEmpty
                    ? "Create a Discord app and paste its ID here."
                    : "Clear the ID and save to disconnect Discord.")
        }
    }

    private var gameSection: some View {
        Section {
            ForEach($rules) { $rule in
                let id = rule.id
                GameRuleRow(rule: $rule, focusedRule: $focusedRule) {
                    rules.removeAll { $0.id == id }
                }
            }
            Button {
                let rule = GameRule()
                rules.append(rule)
                focusedRule = rule.id
            } label: {
                Label("Add Game", systemImage: "plus")
            }
            .buttonStyle(.link)
        } header: {
            Text("Game Overrides")
        } footer: {
            Text("Leave the name or icon blank for automatic detection.")
        }
        .onChange(of: rules) { saveError = nil }
    }

    private func save() {
        do {
            try Preferences.save(applicationID: applicationID, rules: rules, details: details)
            close(true)
        } catch {
            saveError = error.localizedDescription
        }
    }
}
