# ReChord iOS port

This branch is the iOS port work inside the existing `aerfaaa/voxtrona-ios` repository. The Android ReChord repository remains untouched.

## Important: this is a port, not an APK conversion

iOS cannot execute an Android APK. ReChord's current Gradle project configures Android/JVM targets, not Kotlin/Native iOS targets. Its Android application layer, Android audio services, storage/permissions, and Android UI cannot be compiled into an iPhone app unchanged.

The existing app in this repository is a native SwiftUI iOS application. The safest route is to port ReChord's user-facing behaviour into this app using native iOS frameworks, while selectively translating/reusing platform-neutral algorithms and data models where their dependencies permit it.

## Port strategy

1. **Establish a working iOS baseline.** Build and test the existing Xcode project on a macOS GitHub Actions runner before changing playback or library code.
2. **Audit reusable ReChord logic.** Identify pure Kotlin models/algorithms separately from JVM-only networking, Android APIs, Compose UI, and native audio code. Do not assume a source set is iOS-compatible just because it is under `commonMain`.
3. **Map the core experience.** Port local library metadata, playlists, queue semantics, playback state, lyrics, artwork presentation, and player skins into the existing Swift models and SwiftUI views.
4. **Use native iOS audio.** Implement playback, background audio, lock-screen controls, audio interruptions, file access, and external DAC routing with AVFoundation and the relevant Apple frameworks. Android audio/USB implementations are not portable.
5. **Add advanced features incrementally.** AutoMix, synced lyrics, ReplayGain/EQ, and alternate player skins each need their own iOS implementation and tests. Keep features marked unsupported until verified on-device.
6. **Validate on a real iPhone.** Simulator builds cannot verify all audio routes, background behaviour, headphone/DAC compatibility, or signing behaviour.

## Current status

- [x] Use the existing `voxtrona-ios` repository.
- [x] Create an isolated `rechord-ios-port` development branch.
- [x] Keep the original ReChord Android repository unchanged.
- [ ] Confirm the existing iOS baseline builds on GitHub Actions.
- [ ] Complete a file-by-file audit of ReChord's shared code and third-party licenses.
- [ ] Implement the first ReChord feature in Swift and add tests.
- [ ] Build and test on a physical iPhone.

## Licensing

ReChord is GPL-3.0 and its repository includes notices for third-party components with their own license terms. Private modification/use does not by itself require publishing the modified source. Keep copyright and license notices intact; if the app is ever distributed, review and satisfy the applicable GPL and third-party obligations before sharing it.
