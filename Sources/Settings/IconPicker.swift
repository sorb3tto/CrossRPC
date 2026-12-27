//
//  IconPicker.swift
//  CrossRPC
//
//  Created by cranci on 25/12/2026.
//

import SwiftUI
import UniformTypeIdentifiers

struct IconPicker: View {
    @Binding var url: String
    @ViewState private var preview: IconUpload?
    @ViewState private var fileError: String?

    var body: some View {
        Button("Choose…", action: choose)
            .buttonStyle(.bordered)
            .fixedSize()
            .help("Choose a game icon")
            .sheet(item: $preview) { icon in
                UploadPreview(icon: icon, url: $url)
            }
            .alert(
                "Can’t open image",
                isPresented: Binding(
                    get: { fileError != nil }, set: { if !$0 { fileError = nil } })
            ) {
                Button("OK") { fileError = nil }
            } message: {
                Text(fileError ?? "")
            }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.prompt = "Preview"
        panel.message = "Square images work best."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        do {
            preview = try IconUpload(file: file)
        } catch {
            fileError = error.localizedDescription
        }
    }
}

private struct UploadPreview: View {
    let icon: IconUpload
    @Binding var url: String
    @Environment(\.dismiss) private var dismiss
    @ViewState private var uploading = false
    @ViewState private var uploadError: String?

    var body: some View {
        VStack(spacing: 14) {
            if let image = NSImage(data: icon.png) {
                Image(nsImage: image).resizable().scaledToFit()
                    .frame(width: 112, height: 112)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
            }
            Text("Upload this game icon?").font(.headline)
            Text(
                "Anyone with the Catbox link can see this image. Canceling Settings or resetting the icon won’t delete it."
            )
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            if let error = uploadError {
                Text(error).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                if uploading { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Upload to Catbox") { upload() }.buttonStyle(.borderedProminent)
            }
            .disabled(uploading)
        }
        .padding(24)
        .frame(width: 390)
        .interactiveDismissDisabled(uploading)
    }

    private func upload() {
        uploading = true
        uploadError = nil
        Task {
            defer { uploading = false }
            do {
                url = try await icon.upload()
                dismiss()
            } catch {
                uploadError = error.localizedDescription
            }
        }
    }
}
