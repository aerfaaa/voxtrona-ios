# ReChord source-to-iOS port ledger

This ledger tracks translation of the original ReChord implementation, not feature imitation.

**Source:** `dabestakoh/ReChord`, branch `main`  
**Target:** `aerfaaa/voxtrona-ios`, branch `rechord-ios-port`

## Translation rules

- Port the original algorithms and state transitions from the Kotlin source; do not substitute a newly designed implementation that merely looks similar.
- Replace Android-only platform calls with the closest iOS API only at the platform boundary.
- Preserve edge cases, defaults, ordering, error handling, and user-visible behaviour.
- Every translated unit must be compared against the Kotlin implementation and covered by equivalent test cases before it is marked complete.
- A Swift file that existed before this port is **not** considered translated merely because it has a similar feature.
- Record unavoidable platform differences explicitly. Do not mark an Android-only feature as complete if iOS cannot provide equivalent behaviour.

## Source audit and status

| Original ReChord source | Responsibility | iOS destination | Status |
|---|---|---|---|
| `app/src/main/java/com/music/bitchord/MainActivity.kt` | Android app entry point, Compose shell, lifecycle and navigation wiring | SwiftUI app entry point and root navigation (to be mapped after UI audit) | Audited at a high level; not translated |
| `app/src/main/java/com/music/bitchord/data/LocalSongSorting.kt` | Local song/group sorting, metadata normalization, duration parsing and deterministic tie-breakers | `ios/Sources/Services/ReChordLocalSorting.swift` | Existing Swift file predates source port; **not yet verified as a faithful translation** |
| `app/src/main/java/com/music/bitchord/data/LocalArtistSplitter.kt` | Atomic-artist protection, collaboration delimiter parsing, suffix handling and de-duplication | `ios/Sources/Services/ReChordLocalSorting.swift` (`ReChordLocalArtistSplitter`) | Swift translation committed; parity tests added; CI verification pending |
| `app/src/main/java/com/music/bitchord/data/LocalGroups.kt` | Local album/artist/genre/year/folder grouping and stable page IDs | `ios/Sources/Services/ReChordLocalSorting.swift` (`ReChordLocalGroupIdentity`, `ReChordLocalAlbumCredit`) | Stable page-ID rules and album-credit normalization/resolution translated with parity tests; release-key grouping, folder hierarchy, artwork selection, sorting and caches remain outstanding. The current iOS Song model does not yet retain ReChord's full local file path, so path-dependent parity is blocked pending a model/importer port |
| `app/src/main/java/com/music/bitchord/data/LocalAudioMetadata.kt` | Android MediaMetadataRetriever metadata extraction and fallback | AVFoundation / AudioToolbox metadata adapter | Source inspected; platform mapping required; not translated |

## Completion criteria

A row can move to **Translated and verified** only when:
1. The complete original source unit and its direct dependencies have been inspected.
2. The Swift implementation preserves the original decision logic and edge cases.
3. Kotlin tests or behaviour examples have equivalent Swift tests, including boundary cases.
4. The iOS target builds and the tests pass.
5. Any platform limitation is documented separately from the translated logic.

## Important current truth

The pre-existing Swift player in this repository is not a completed ReChord port. It must not be represented as one. This ledger starts the source-by-source replacement process while preserving the existing Git history for traceability and rollback.
