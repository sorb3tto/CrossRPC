//
//  IconUploadTests.swift
//  CrossRPC
//
//  Created by cranci on 25/12/2026.
//

import Foundation
import ImageIO
import UniformTypeIdentifiers

private final class MockUpload: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        precondition(request.url?.absoluteString == "https://catbox.moe/user/api.php")
        precondition(request.httpMethod == "POST")
        var data = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            var buffer = [UInt8](repeating: 0, count: 8192)
            while true {
                let n = stream.read(&buffer, maxLength: 8192)
                if n <= 0 { break }
                data.append(contentsOf: buffer.prefix(n))
            }
        }
        let header = String(decoding: data.prefix(400), as: UTF8.self)
        precondition(header.contains("name=\"fileToUpload\"; filename=\"icon.png\""))
        precondition(header.contains("name=\"reqtype\"\r\n\r\nfileupload"))
        precondition(!header.contains("private-"))
        precondition(data.range(of: Data([137, 80, 78, 71, 13, 10, 26, 10])) != nil)
        let rejected = request.value(forHTTPHeaderField: "X-Test") == "reject"
        let result = rejected ? "unexpected response" : "https://files.catbox.moe/example.png\n"
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(result.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main
struct IconUploadTests {
    static func main() async throws {
        let file = URL.temporaryDirectory.appending(path: "private-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: file) }
        let context = CGContext(
            data: nil, width: 1200, height: 1200, bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let destination = CGImageDestinationCreateWithURL(
            file as CFURL, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        let icon = try IconUpload(file: file)
        let source = CGImageSourceCreateWithData(icon.png as CFData, nil)!
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        precondition(image.width == 1024 && image.height == 1024)
        do {
            _ = try IconUpload(file: URL(fileURLWithPath: "README.md"))
            preconditionFailure("Accepted text as an image")
        } catch IconUpload.Failure.unreadable {}

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockUpload.self]
        var link = try await icon.upload(using: URLSession(configuration: config))
        precondition(link == "https://files.catbox.moe/example.png")
        config.httpAdditionalHeaders = ["X-Test": "reject"]
        do {
            link = try await icon.upload(using: URLSession(configuration: config))
            preconditionFailure("Accepted malformed response")
        } catch IconUpload.Failure.rejected {}
        precondition(link == "https://files.catbox.moe/example.png")
        print("Local image conversion and mock upload tests passed")
    }
}
