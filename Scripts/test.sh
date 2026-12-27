#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
mkdir -p build/.cache

compile() {
    swiftc -swift-version 6 -warnings-as-errors -module-cache-path build/.cache "$@"
}

compile Sources/App/ActivityStatus.swift Sources/Discord/Discord.swift \
    Sources/Games/*.swift Sources/Artwork/IconCatalog.swift \
    Sources/Settings/Preferences.swift Tests/main.swift -o build/tests
python3 Tests/ipc.py

compile Sources/Artwork/IconUpload.swift Tests/IconUploadTests.swift -o build/icon-tests
build/icon-tests
