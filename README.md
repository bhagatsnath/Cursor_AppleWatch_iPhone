# Cursor for iPhone & Apple Watch

Control the Mac pointer from an iPhone or Apple Watch over Bluetooth Low Energy. This project contains the two controller apps. Run the companion **Cursor Mac** app on the Mac you want to control.

## Controls

| Control | iPhone | Apple Watch |
| --- | --- | --- |
| Move pointer | Swipe the trackpad | Drag across the trackpad |
| Left click | Tap | Tap |
| Right click | Hold, or tap with two fingers | Hold and release without moving |
| Scroll | Swipe with two fingers | Rotate the Digital Crown |
| Drag | Tap Drag, move the pointer, then tap Release | Tap Drag, move the pointer, then tap Release |

Open **Actions** on iPhone, or swipe up from the bottom controls on either device, for Spotlight, Mission Control, Play/Pause, Return, Delete, Escape, Copy, Paste, and the left and right arrow keys. The keyboard field sends text to the focused Mac app when submitted.

## Requirements

- A Mac running the companion project from `Cursor_Mac`, with Bluetooth enabled.
- An iPhone and/or Apple Watch with Bluetooth enabled. Use physical devices for the Bluetooth connection.
- Xcode with support for the project's `project.xcproj` format and the configured iOS/watchOS deployment targets (currently 27.3).
- An Apple development team configured in Xcode for installing on devices.

## Setup and run

1. Complete the local key setup below and configure the same key on the Mac.
2. Open `Cursor.xcodeproj` in Xcode. Under **Signing & Capabilities**, select your team and use unique bundle identifiers if needed for your account.
3. Build and run the **Cursor** scheme on iPhone, or **Cursor Watch App** on Apple Watch.
4. Launch the Mac app and grant Bluetooth and Accessibility permissions. See the companion `Cursor_Mac` README for details.
5. Allow Bluetooth access on the controller when prompted. The app scans for the Mac service automatically. Once connected, the Mac menu shows **Device Connected**.

Keep the controller app open while using it. No manual Bluetooth pairing in System Settings is required by the app.

## Configure the local key

`Secure.swift` is intentionally ignored by Git. Both projects need this file to compile, and the Mac and controller must use the **same 32-byte key**.

1. Generate a key locally with `openssl rand -base64 32`.
2. Create `Secure.swift` at the path shown below using the template. Replace `REPLACE_WITH_BASE64_KEY` with the generated value.
3. Copy the same file to the other project using a trusted local transfer. Keep the key out of Git, screenshots, and shared logs.

```swift
import Foundation
import CoreBluetooth
import CryptoKit

let mouseServiceID = CBUUID(string: "7A1E0001-5C3B-4E8A-9D2F-1B6C4A9E0F10")
let mouseCharacteristicID = CBUUID(string: "7A1E0002-5C3B-4E8A-9D2F-1B6C4A9E0F10")
let helloCharacteristicID = CBUUID(string: "7A1E0003-5C3B-4E8A-9D2F-1B6C4A9E0F10")

enum Secure {
    private static let secret = "REPLACE_WITH_BASE64_KEY"
    private static let key: SymmetricKey = {
        guard let data = Data(base64Encoded: secret), data.count == 32 else {
            fatalError("Set a valid 32-byte base64 key in Secure.swift")
        }
        return SymmetricKey(data: data)
    }()

    static func randomNonce() -> Data {
        SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
    }

    static func seal(_ data: Data, context: Data) -> Data? {
        try? ChaChaPoly.seal(data, using: key, authenticating: context).combined
    }

    static func open(_ data: Data, context: Data) -> Data? {
        guard let box = try? ChaChaPoly.SealedBox(combined: data) else { return nil }
        return try? ChaChaPoly.open(box, using: key, authenticating: context)
    }
}
```

The UUIDs must match on both sides. The key is embedded in the built apps, so treat this as a personal-device setup and avoid distributing builds containing your key. If an earlier key was committed or shared, rotate it in both projects. Ignoring a file does not remove it from Git history.

Place the file at `Shared/Secure.swift` in this repository and `Mac Pointer/Secure.swift` in `Cursor_Mac`.

## Project layout

- `Cursor/` — iPhone interface and touch gestures.
- `Cursor Watch App/` — Watch interface and Digital Crown handling.
- `Shared/MouseLink.swift` — Bluetooth central, encrypted command transport, and connection state.
- `Shared/Secure.swift` — local key and shared Bluetooth identifiers, ignored by Git.

## Build checks

After creating the local key file, list the available schemes and build for the simulator:

```sh
xcodebuild -list -project Cursor.xcodeproj
xcodebuild -project Cursor.xcodeproj -scheme Cursor -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build
xcodebuild -project Cursor.xcodeproj -scheme 'Cursor Watch App' -destination 'generic/platform=watchOS Simulator' CODE_SIGNING_ALLOWED=NO build
```

Simulator builds check compilation. Test Bluetooth and pointer actions with physical devices and the Mac app.

## Troubleshooting

- **Looking for Mac:** Launch the Mac app, enable Bluetooth on both devices, and check Bluetooth permissions.
- **Connecting but never connected:** Verify that both local `Secure.swift` files contain the same key and UUIDs, then rebuild and relaunch both apps.
- **Connected but pointer does not move:** Enable the Mac app under **System Settings → Privacy & Security → Accessibility**. Relaunch it if macOS requests it.
- **Connection drops:** Keep the controller in the foreground and within Bluetooth range. Reopen the app to reconnect.
- **Missing Secure.swift during build:** Create the ignored local file using the template above.
