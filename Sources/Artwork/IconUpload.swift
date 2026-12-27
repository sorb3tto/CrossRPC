//
//  IconUpload.swift
//  CrossRPC
//
//  Created by cranci on 25/12/2026.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

struct IconUpload: Identifiable {
    let id = UUID()
    let png: Data

    enum Failure: LocalizedError {
        case unreadable, rejected

        var errorDescription: String? {
            switch self {
            case .unreadable: return "Couldn’t read this image. Try a PNG or JPEG."
            case .rejected: return "Catbox didn’t return an image link. Try again or use an HTTPS URL."
            }
        }
    }

    init(file: URL) throws {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 1024,
        ]
        let output = NSMutableData()
        guard file.isFileURL, let source = CGImageSourceCreateWithURL(file as CFURL, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
            let destination = CGImageDestinationCreateWithData(
                output, UTType.png.identifier as CFString, 1, nil)
        else { throw Failure.unreadable }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw Failure.unreadable }
        png = output as Data
    }

    private static let session = URLSession(configuration: .ephemeral)

    func upload(using session: URLSession = IconUpload.session) async throws -> String {
        let (data, response) = try await session.data(for: uploadRequest())
        let value = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        let link = #"^https://files[.]catbox[.]moe/[A-Za-z0-9_-]+[.]png$"#
        guard (response as? HTTPURLResponse)?.statusCode == 200,
            value.range(of: link, options: .regularExpression) != nil
        else { throw Failure.rejected }
        return value
    }

    private func uploadRequest() -> URLRequest {
        let boundary = "CrossRPC-" + id.uuidString
        var request = URLRequest(url: URL(string: "https://catbox.moe/user/api.php")!, timeoutInterval: 45)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        let header = [
            "--\(boundary)", "Content-Disposition: form-data; name=\"reqtype\"", "", "fileupload",
            "--\(boundary)", "Content-Disposition: form-data; name=\"fileToUpload\"; filename=\"icon.png\"",
            "Content-Type: image/png", "", "",
        ].joined(separator: "\r\n")
        request.httpBody = Data(header.utf8) + png + Data("\r\n--\(boundary)--\r\n".utf8)
        return request
    }
}
