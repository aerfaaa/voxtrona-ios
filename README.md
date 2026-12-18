# Auralis for iOS

An independent, local-file music player in Swift and SwiftUI. The repository retains its original name. The app uses original generated icons and does not include Voxtrona source, artwork or branding.

## Build

Use a Mac with Xcode 16 or later and an installed iOS SDK. The deployment target is iOS 17. Apple Translation and headphone head tracking require newer OS versions and compatible devices.

1. Open `VoxtronaIOS.xcodeproj` in Xcode.
2. Select the shared `VoxtronaIOS` scheme and an installed iPhone simulator.
3. Build and run. Import music through the Files picker in Listen or Library.
4. For an iPhone, select your development team for the app and widget targets, use unique bundle IDs and an app group registered to that team, and enable Developer Mode on the phone. Update the group identifier in `Player.swift`, `AuralisWidget.swift` and the generator if you change it.
5. Enable App Groups and Head Pose for the app as supported by your provisioning profile. If Head Pose is unavailable, remove its entitlement from `ios/Auralis.entitlements` and keep head tracking off. Spatial positioning can still be tested without head tracking.

The project is checked in. To regenerate after adding or removing Swift files, run `python3 Tools/generate_project.py` from the repository root. The generator also writes original icons, plists and entitlement files. Keep custom signing settings outside the generator or reapply them afterward.

## Tests

In Xcode use Product → Test, or list available destinations and select an installed simulator.

```sh
xcodebuild -list -project VoxtronaIOS.xcodeproj
xcodebuild -showdestinations -project VoxtronaIOS.xcodeproj -scheme VoxtronaIOS
xcodebuild -project VoxtronaIOS.xcodeproj -scheme VoxtronaIOS -destination 'platform=iOS Simulator,name=iPhone 16' test
```

Replace the example destination with one listed by Xcode. Test audio routing, background playback, interruption recovery, crossfade, signing, widgets and head tracking on a physical iPhone.

## Status

The Windows development host has no Xcode, Apple SDK or simulator. Swift syntax was checked with a parser and the project files were structurally checked. The app and tests have **not** been compiled or run with Apple tools. See [feature coverage](docs/feature-coverage.md) for implementation limits and [architecture](docs/architecture.md) for the design.

Audio is copied into the app's Application Support directory on import. Backups contain metadata, playlists, favourites, settings and listening history. Import the audio files on the destination device before restoring to reconnect playlists by file hash.
