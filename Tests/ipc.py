import json
import socket
import struct
import subprocess
import tempfile

HEADER = struct.Struct("<II")


def send(client, opcode, payload):
    data = json.dumps(payload).encode()
    client.sendall(HEADER.pack(opcode, len(data)) + data)


def receive(client):
    header = client.recv(HEADER.size, socket.MSG_WAITALL)
    opcode, size = HEADER.unpack(header)
    return opcode, json.loads(client.recv(size, socket.MSG_WAITALL))


def check_activity(client, title, since=123, artwork=None, details="CrossOver"):
    opcode, body = receive(client)
    assert opcode == 1 and body["cmd"] == "SET_ACTIVITY"
    activity = body["args"]["activity"]
    if title is None:
        assert activity is None
    else:
        assert "state" not in activity and activity["status_display_type"] == 0
        assert activity["name"] == title and activity.get("details") == details
        assert activity["timestamps"]["start"] == since
        if artwork:
            assert activity["assets"]["large_image"] == artwork
            assert activity["assets"]["large_text"] == title
        else:
            assert "assets" not in activity
    send(client, 1, {"nonce": body["nonce"]})


with tempfile.TemporaryDirectory(dir="/tmp") as directory, socket.socket(socket.AF_UNIX) as server:
    path = directory + "/discord-ipc-3"
    server.bind(path)
    server.listen()
    server.settimeout(10)
    with subprocess.Popen(["build/tests", path]) as proc, server.accept()[0] as client:
        client.settimeout(5)
        assert receive(client) == (0, {"v": 1, "client_id": "123456789012345678"})
        send(client, 3, {"ping": True})
        assert receive(client) == (4, {"ping": True})
        send(client, 1, {"evt": "READY"})
        check_activity(client, "New Game", artwork="https://shared.fastly.steamstatic.com/store_item_assets/steam/apps/123/logo.png")
        for title in ["Test Game", "Unknown", None, "Replay"]:
            check_activity(client, title)
        check_activity(client, "Replay", since=456)
        check_activity(client, "Replay", since=456, artwork="https://example.com/icon.png")
        check_activity(client, "Replay", since=456, details="Custom")
        check_activity(client, "Replay", since=456, details=None)
        check_activity(client, None)
        assert proc.wait(timeout=5) == 0

print("Preferences, game detection and Discord IPC tests passed")
