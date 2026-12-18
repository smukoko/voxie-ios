# Voxie for iPhone

A personal iPhone app: read and listen to your Voxie books (word-by-word transcript, marks), plus a Radar of books to read that Claude fills. Data comes from your own Voxie server.

Personal use only, not on the App Store.

## Build

The Xcode project is generated with [XcodeGen](https://github.com/yonaskolb/XcodeGen):

```sh
brew install xcodegen
xcodegen generate
open Voxie.xcodeproj
```

Install on the phone from Xcode with a free Apple account (Personal Team); the app must be reinstalled every 7 days.

## Install on your iPhone

Once, on the Mac:

1. Install **Xcode** from the Mac App Store, open it once and let it install its components. An iPhone on iOS 26 needs Xcode 26 or later.
2. Install XcodeGen and get the code:
   ```sh
   brew install xcodegen
   git clone https://github.com/smukoko/voxie-ios.git ~/Projects/voxie-ios
   cd ~/Projects/voxie-ios && xcodegen generate && open Voxie.xcodeproj
   ```
   (Already cloned: `cd ~/Projects/voxie-ios && git pull && xcodegen generate && open Voxie.xcodeproj`.)
3. Xcode → **Settings → Accounts** → **+** → Apple ID: sign in with your normal Apple ID (free).
4. In the project, select the **Voxie** target → **Signing & Capabilities**: tick *Automatically manage signing*, set **Team** to *Your Name (Personal Team)*. If Xcode says the bundle identifier is not available, change it to something of your own, e.g. `be.voxie.app.yourname`.

With the iPhone:

5. Connect it with a cable, unlock it and tap **Trust** on "Trust this computer?".
6. On the iPhone: **Settings → Privacy & Security → Developer Mode** → on, and restart when asked (the switch appears once Xcode has seen the phone).
7. In Xcode, pick your iPhone at the top as the run destination and press **▶︎** (Cmd+R).
8. The first time, the iPhone refuses to open it: **Settings → General → VPN & Device Management** → your Apple ID → **Trust**. Press ▶︎ again.
9. In the app: **Connect** → your Voxie gateway's address (e.g. `<server-ip>:3000`, the address your Kobo uses), your Kobo's Voxie name and password.

Every 7 days the free signing expires: plug the phone in and press ▶︎ again. `xcodegen generate` resets the Team, so set it again after regenerating.

## CI

`.github/workflows/ios.yml` builds the app on a macOS runner, runs the unit and UI tests, and uploads simulator screenshots (dark and light) as the `screenshots` artifact.
