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

## CI

`.github/workflows/ios.yml` builds the app on a macOS runner, runs the unit and UI tests, and uploads simulator screenshots (dark and light) as the `screenshots` artifact.
