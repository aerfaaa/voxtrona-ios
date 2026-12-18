# iOS MVP — milestone 0.1

## Implemented

- Native SwiftUI app entry point.
- Dark-mode Listen, Library, and Sound tabs.
- Artwork-inspired placeholder tiles and recent-track list.
- Shared player state for selecting tracks, play/pause state, and next/previous track selection.
- Mini-player layout.
- Ten-band equalizer UI prototype.

## Not implemented yet

This is a UI and state-management scaffold, not a functioning music player.

- No audio files are loaded or played.
- The play/pause button currently changes UI state only.
- The progress indicator is not connected to playback.
- Equalizer sliders do not process audio.
- Search, lyrics, playlists, downloads, streaming, and spatial audio are not implemented.
- Sample track metadata is placeholder content.

## Build on macOS

1. Install Xcode and XcodeGen.
2. Clone this repository.
3. From the repository root, run `xcodegen generate`.
4. Open `VoxtronaIOS.xcodeproj` in Xcode.
5. Select an iPhone simulator and run.

The deployment target is iOS 17.0. A real-device build requires an appropriate Apple signing setup.

## Next milestone

Implement local audio playback using AVFoundation, starting with user-selected audio files. Add playback progress, seek, previous/next, and Now Playing metadata before integrating any online music source.
