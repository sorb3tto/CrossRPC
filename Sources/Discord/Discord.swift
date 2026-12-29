//
//  Discord.swift
//  CrossRPC
//
//  Created by cranci on 22/12/2026.
//

import Darwin
import Foundation

private struct RPCError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

private enum Opcode: UInt32 {
    case handshake = 0
    case frame = 1
    case close = 2
    case ping = 3
    case pong = 4
}

private struct Presence: Equatable {
    let details: String
    let title: String
    let since: Int
    let image: String?

    var payload: [String: Any] {
        let name = String(title.prefix(Discord.activityTextLimit))
        var card: [String: Any] = [
            "type": 0, "name": name,
            "timestamps": ["start": since], "status_display_type": 0,
        ]
        if !details.isEmpty { card["details"] = details }
        if let image {
            card["assets"] = ["large_image": image, "large_text": name]
        }
        return card
    }
}

final class Discord {
    static let activityTextLimit = 128

    private var fd: Int32 = -1
    private var currentID = ""
    private var published: Presence?
    private let openSocket: () throws -> Int32

    init(openSocket: @escaping () throws -> Int32 = Discord.connectToDiscord) {
        self.openSocket = openSocket
    }

    deinit { disconnect() }

    func clearAndDisconnect() {
        if published != nil {
            try? update(id: currentID, game: nil, since: 0)
        }
        disconnect()
    }

    private func disconnect() {
        if fd >= 0 { close(fd) }
        fd = -1
        published = nil
    }

    private static let defaultPaths: [String] = {
        let environment = ProcessInfo.processInfo.environment
        let dirs =
            ["XDG_RUNTIME_DIR", "TMPDIR", "TMP", "TEMP"].compactMap { environment[$0] }
            .filter { $0.hasPrefix("/") } + [
                NSTemporaryDirectory(), "/tmp",
                URL.applicationSupportDirectory.appending(path: "discord").path,
            ]
        var seen = Set<String>()
        return dirs.filter { seen.insert($0).inserted }.flatMap { dir in
            (0..<10).map { URL(fileURLWithPath: dir).appendingPathComponent("discord-ipc-\($0)").path }
        }
    }()

    private static func connectToDiscord() throws -> Int32 {
        try connectToDiscord(paths: defaultPaths)
    }

    static func connectToDiscord(paths: [String]) throws -> Int32 {
        for path in paths {
            var addr = sockaddr_un()
            addr.sun_family = sa_family_t(AF_UNIX)
            addr.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
            guard path.utf8.count < MemoryLayout.size(ofValue: addr.sun_path) else { continue }
            withUnsafeMutableBytes(of: &addr.sun_path) { $0.copyBytes(from: path.utf8) }
            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { continue }
            var flag: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &flag, socklen_t(MemoryLayout.size(ofValue: flag)))
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            for opt in [SO_RCVTIMEO, SO_SNDTIMEO] {
                setsockopt(fd, SOL_SOCKET, opt, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout)))
            }
            let result = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            var uid: uid_t = 0
            var gid: gid_t = 0
            if result == 0, getpeereid(fd, &uid, &gid) == 0, uid == geteuid() { return fd }
            close(fd)
        }
        throw RPCError("Waiting for Discord desktop")
    }

    private func sendFrame(_ op: Opcode, _ data: Data) throws {
        let frame =
            [op.rawValue.littleEndian, UInt32(data.count).littleEndian].withUnsafeBytes { Data($0) } + data
        try frame.withUnsafeBytes { buffer in
            var offset = 0
            while offset < buffer.count {
                let n = write(fd, buffer.baseAddress! + offset, buffer.count - offset)
                guard n > 0 else { throw RPCError("Discord disconnected") }
                offset += n
            }
        }
    }

    private func receive(_ count: Int) throws -> Data {
        var data = Data(count: count)
        try data.withUnsafeMutableBytes { buffer in
            var offset = 0
            while offset < count {
                let n = read(fd, buffer.baseAddress! + offset, count - offset)
                guard n > 0 else { throw RPCError("Discord disconnected") }
                offset += n
            }
        }
        return data
    }

    private func readFrame() throws -> [String: Any]? {
        let header = try receive(8)
        let (rawOpcode, size) = header.withUnsafeBytes {
            (
                $0.loadUnaligned(as: UInt32.self).littleEndian,
                $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self).littleEndian
            )
        }
        guard let op = Opcode(rawValue: rawOpcode), size <= 1_048_576 else {
            throw RPCError("Invalid Discord packet")
        }
        let data = try receive(Int(size))
        switch op {
        case .ping:
            try sendFrame(.pong, data)
            return nil
        case .pong:
            return nil
        case .handshake, .frame, .close:
            break
        }

        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw RPCError("Invalid Discord response")
        }
        if op == .close || json["evt"] as? String == "ERROR" {
            let error = json["data"] as? [String: Any] ?? json
            throw RPCError(error["message"] as? String ?? "Discord refused the connection")
        }
        return json
    }

    private func request(_ body: [String: Any], nonce: String? = nil) throws {
        try sendFrame(nonce == nil ? .handshake : .frame, JSONSerialization.data(withJSONObject: body))
        for _ in 0..<20 {
            guard let reply = try readFrame() else { continue }
            if let nonce {
                if reply["nonce"] as? String == nonce { return }
            } else if reply["evt"] as? String == "READY" {
                return
            }
        }
        throw RPCError("Missing Discord response")
    }

    private func ensureConnection(id: String) throws {
        if currentID != id { disconnect() }
        if fd < 0 {
            fd = try openSocket()
            try request(["v": 1, "client_id": id])
            currentID = id
        }

        var event = pollfd(fd: fd, events: Int16(POLLIN), revents: 0)
        while poll(&event, 1, 0) > 0 { _ = try readFrame() }
    }

    func update(
        id: String, game: String?, since: Int, image: String? = nil,
        details: String = Preferences.defaultDetails
    ) throws {
        do {
            try ensureConnection(id: id)
            let presence = game.map { Presence(details: details, title: $0, since: since, image: image) }
            guard presence != published else { return }

            let nonce = UUID().uuidString
            var args: [String: Any] = ["pid": getpid(), "activity": NSNull()]
            if let presence { args["activity"] = presence.payload }
            try request(["cmd": "SET_ACTIVITY", "args": args, "nonce": nonce], nonce: nonce)
            published = presence
        } catch {
            disconnect()
            throw error
        }
    }
}
