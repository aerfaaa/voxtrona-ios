# Architecture

## Application

The SwiftUI entry point owns a SwiftData container and a single main-actor `Player`. Views observe playback state and query the persistent models. The app target includes the original local prototype only as a preserved reference under `Prototypes/SwiftUIScaffold`. Its old XcodeGen specification is archived there.

## Services

- `LibraryFiles` copies selected files while their external access is active, hashes the copy to detect duplicates, reads AVFoundation metadata and stores a local file reference.
- `AudioEngine` owns two player nodes, deck mixers, equalizer, reverb and time-pitch processing. Compatible adjacent files can be scheduled on one node. Crossfade uses two decks when formats match. Spatial rendering uses an environment node.
- `Player` coordinates queue state, seeking, sleep, playback restoration, listening time, remote commands and audio-session notifications. Playback time comes from the audio node. Listening time uses elapsed wall time while playing and discards long timer stalls.
- `Backup` exports versioned JSON and reconnects playlist entries through content hashes on restore. Audio files are not included.
- `WidgetSnapshot` publishes current metadata and a thumbnail to an app group. Widget links open the app to execute playback actions. App Shortcuts expose playback actions through App Intents.

## Persistence

SwiftData stores songs, playlist IDs and listening sessions. Imported audio is stored under Application Support/Music. UserDefaults stores sound and appearance preferences and the last queue and position. Widget snapshots use an app-group defaults suite.

## Boundaries

The app has no server dependency. File decoding and metadata availability depend on the installed Apple frameworks. Protected music and external streaming services are outside the local-file importer. See the coverage report for hardware and unverified behavior.
