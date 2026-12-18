# Feature coverage

## Playback and collection fixes

- Playlist deletion resolves the displayed selection to song IDs before mutating the playlist.
- Queue entries have independent IDs, including repeated songs. Moves reject stale snapshots and invalid offsets, and deletion affects upcoming entry IDs only. Removing a library song preserves the current occurrence.
- A Codable playback snapshot persists the current queue occurrence, position, queue, shuffle, repeat and original ordering. Restoration drops missing tracks, clamps position and rejects a missing current entry. Launch restores paused. Legacy position data is read when no snapshot exists.
- Crossfades use a pause-aware envelope. Stopping or replacing a deck invalidates its scheduled completions and resets its gain. Incompatible formats finish the current track before switching. End-of-track handling prioritises prepared audio, then repeat or advance, then stop.
- XCTest cases cover multi-delete, duplicate queue entries, stale moves, snapshot restoration, fade timing, stale completions, format compatibility and end-of-track decisions. Apple execution remains pending on macOS.

All implementation entries below are source-level assessments. An Apple build and device verification remain outstanding.

| Area | Implementation | Limits and verification |
| --- | --- | --- |
| Import | Files picker, local copy, content hash deduplication, AVFoundation metadata and artwork | Decoding depends on the OS and file; MP3, AAC, M4A, WAV, AIFF and FLAC need device tests. Unsupported imports report failure. |
| Library | Search, sort direction, album/artist/genre/folder browsing, favourites, selection, playlists, history and most played | Folder labels reflect the selected parent. Imported files form the offline collection. |
| Backup | JSON export and restore for playlists, favourites, history and preferences | Audio must be imported separately. Restoring adds playlists; missing file hashes are skipped. |
| Playback | Play/pause, seek, previous/next, shuffle, repeat, queue editing, session restoration, sleep timer | Gapless scheduling requires matching formats. Crossfade uses a timer and matching formats. Different formats restart the engine. Verify timing and route changes on devices. |
| System media | Audio background mode, audio session, remote commands, Now Playing, interruptions and unplug handling | Bluetooth, lock screen and background behavior need physical testing. |
| Player | Expandable mini-player, artwork palette, scrubbing, controls, system volume, swipe navigation | Artwork uses a generated fallback when absent. Landscape uses scrolling. |
| Sound | Ten bands, four precision filters, presets, preamp, bass/treble, reverb, speed/pitch, bypass and headroom | Response graph is an approximation. Clipping prevention and real-time performance require listening and measurement. Stereo width, crossfeed, mono, vocal reduction and loudness normalization are unimplemented. |
| Spatial | Virtual position, orbit, position lock and optional system head tracking | Head tracking requires iOS 18+, compatible headphones and Head Pose entitlement. Arbitrary room dimensions are unimplemented. No branded audio technology is claimed. |
| Lyrics | Embedded text, manual editing, LRC import, timed lines, offset, sharing, Apple Translation and text transliteration | Word-level timing and automatic external matching are unimplemented. Translation requires supported languages and a supported device. |
| Replay | Week/month/year/all-time totals, counted plays, rankings, hour chart, profile and share card | Counts use 30 seconds or half the duration for short tracks. Background timer stalls are discarded. Validate listening totals during extended background playback. |
| Appearance | System/light/dark, accent presets, player styles, tab ordering/visibility and generated alternate icons | Custom arbitrary colors, background presets and per-control visibility remain unimplemented. |
| Sharing | Track cards, artwork-derived colors, lyric and vinyl layouts, aspect ratios, share sheet and Photos saving | Photo permission is requested when saving. Review artwork and lyric rights before sharing. |
| Widgets | Home and Lock Screen widgets, track thumbnail and links for playback | Links open the app. In-place widget playback and Live Activities are unimplemented. App group provisioning is required. |
| Settings | Search, appearance, storage, sleep, history clearing, backup, sound and spatial controls | Search filters settings sections. |
| Tests | XCTest queue, listening policy, LRC, headroom and SwiftData tests; UI navigation test | Tests are written and await an Apple build. No device tests have run here. |

## Build and release blockers

- Windows lacks Xcode, iOS SDKs, simulator runtimes and Apple signing tools. Run the documented build on a Mac and fix any compiler or runtime issues it reveals.
- Device installation needs an Apple development team and compatible provisioning for the app group and optional Head Pose capability.
- Audio quality, gapless transitions, spatial behavior, headphone controls and background execution require hardware testing.
- App Store release requires distribution signing, privacy disclosures, device testing and review. External music services would require their own agreements and are outside this local-file implementation.
