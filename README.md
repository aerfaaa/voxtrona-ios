# ReChord for iOS — port in progress

This branch is being converted into a native Swift/SwiftUI port of the open-source Android application [ReChord](https://github.com/dabestakoh/ReChord).

The original Android Kotlin implementation is the source of truth. The work is a source-to-source port, not a visual recreation or a separately designed music player. Android-specific services, storage access, UI, playback and networking must be replaced with iOS implementations while preserving ReChord's behaviour where Apple's platform permits it.

## Current state

**This is not a complete or installable ReChord iOS app yet.**

The repository still contains legacy Auralis/Voxtrona-era SwiftUI app code. That code is not considered ReChord functionality and is being treated as a temporary scaffold until the corresponding ReChord features are translated and integrated.

Source translations currently added on this branch include:

- ReChord local artist splitting and partial local grouping rules.
- Shared playlist reorder planning.
- 12-band equalizer curves, presets, legacy band migration and peak limiter.
- Queue tier and entry identity models.
- Version-to-version playhead time mapping.
- Automix analysis states and visual artwork timing.
- Offline track-analysis models and confidence-aware transition policy.
- Beat-locked loop-mix planning, lyric/vocal cleanliness checks and its beat clock.
- Canonical YouTube Opus analysis-source selection.

The source-to-iOS ledger records what has and has not been translated: [docs/source-port-ledger.md](docs/source-port-ledger.md).

## Build and verification

Builds and tests are run through the macOS GitHub Actions workflow in [.github/workflows/swift.yml](.github/workflows/swift.yml), because the development environment used for the port does not have Xcode or the iOS SDK installed.

A successful build only verifies the Swift code included in that run. It does not establish full ReChord feature parity or prove that the app is ready for an iPhone.

## Platform boundaries

The iOS version must use iOS-native equivalents for Android-only functionality, including user-granted file access, background audio, media controls, audio routing and widgets. Features that iOS does not expose to third-party apps will be documented as platform limitations rather than silently replaced with different behaviour.

## Licensing

The original ReChord project is GPL-3.0-or-later. Some shared Automix sources explicitly retain AGPL-3.0-or-later obligations from Orchard; their notices are preserved in the corresponding translated Swift files. Review the upstream licences and comply with their terms before redistributing a build.