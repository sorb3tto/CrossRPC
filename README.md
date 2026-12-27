# CrossRPC

<div align="center">

<img src="https://github.com/sorb3tto/CrossRPC/blob/main/Config/CrossRPC.svg" alt="CrossRPC icon" width="128" height="128">

**CrossOver RPC for games**

[![Piattaforma](https://img.shields.io/badge/macOS-14.0%2B-orange?logo=apple)](https://github.com/sorb3tto/CrossRPC)
[![Categoria](https://img.shields.io/badge/Category-Utility-green)](https://github.com/sorb3tto/CrossRPC)

</div>

## Getting Started

Drag CrossRPC from the DMG into Applications and open it with Discord running.

You’ll need a Discord application ID. Create an app in the [Developer Portal](https://discord.com/developers/applications), copy its **Application ID** into CrossRPC and click **Save**.

The controller turns orange when you’re sharing a game. Click it to pause sharing or open Settings. You can change the “CrossOver” line under **Activity details** or leave it blank.

## No Games?

CrossRPC looks through the Steam libraries in your bottles, including mapped drives. It also checks executable names against a local copy of Discord’s app catalog.

You can add a game yourself under **Settings → Game Overrides → Add Game**. Enter the filename (e.g. `game.exe`) and the name you want on your profile. Check **Hide** to keep a game off your profile.

For a custom icon, paste an HTTPS image link or choose a file to preview it. **Upload to Catbox** makes the image public right away. Canceling Settings won’t remove it.

## Building

Open `CrossRPC.xcodeproj` in Xcode and press ⌘R, or use Swift 6 from the terminal.

```sh
./Scripts/build.sh    # build/CrossRPC.app (Intel and Apple silicon)
./Scripts/test.sh
./Scripts/dmg.sh      # build/CrossRPC.dmg (requires Xcode)
```

You can also download the DMG from the artifacts of a successful **Build DMG** run on GitHub Actions.

---

Some code and images were made with AI.
