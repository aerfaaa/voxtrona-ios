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
| `app/src/main/java/com/music/bitchord/data/LocalAlphabet.kt` | Script-grouped locale sorting, leading-article handling, explicit sort tags, jump labels and natural numeric path ordering | `ios/Sources/Services/ReChordLocalAlphabet.swift` | Core grouping, article handling, labels and natural-number/path comparisons translated with tests. Foundation collation replaces Java Collator; locale-version differences remain a documented platform boundary |
| `app/src/main/java/com/music/bitchord/data/LocalSongSorting.kt` | Local song/group sorting, metadata normalization, duration parsing and deterministic tie-breakers | `ios/Sources/Services/ReChordLocalSorting.swift` | Existing Swift file predates source port; **not yet verified as a faithful translation** |
| `app/src/main/java/com/music/bitchord/data/LocalArtistSplitter.kt` | Atomic-artist protection, collaboration delimiter parsing, suffix handling and de-duplication | `ios/Sources/Services/ReChordLocalSorting.swift` (`ReChordLocalArtistSplitter`) | Swift translation committed; parity tests added; CI verification pending |
| `app/src/main/java/com/music/bitchord/data/LocalGroups.kt` | Local album/artist/genre/year/folder grouping and stable page IDs | `ios/Sources/Services/ReChordLocalSorting.swift` (`ReChordLocalGroupIdentity`, `ReChordLocalAlbumCredit`) | Stable page-ID rules, album-credit normalization/resolution, release-key identity, album track ordering, and Local Music hub counts translated with tests. Album browser now uses ReChord release keys and inferred album credits; importer preserves missing ALBUMARTIST as missing and stores the original picked-file path separately from the app-owned playback copy. Track-artist grouping and flat full-path folder grouping are now integrated into the library browser. Album-artist grouping is now integrated in the library browser using resolved release credits. Nested folder hierarchy, artwork selection, group caches, embedded sort-tag support, and full LocalSongSorting comparator parity remain outstanding. |
| `app/src/main/java/com/music/bitchord/data/LocalGroups.kt` (search and album ordering) | Accent-insensitive library search, release ordering and track-tag display decision | `ios/Sources/Services/ReChordLocalSorting.swift` (`ReChordSearchTerm`, `ReChordLocalGroupSongOrdering`, `ReChordLocalReleaseIdentity`, `ReChordLocalHubCounts`) | Search across title/artist/album/album artist/filename, Unicode accent folding, natural filename fallback, disc/track ordering and same-album tag decision and HiBy-style release identity grouping (multiple explicit album artists split only within the same album-title/folder bucket) and Local Music hub album/album-artist counts translated with regression tests. Filename is used in place of Android full local path until the iOS importer retains it |
| `app/src/main/java/com/music/bitchord/data/LocalAudioMetadata.kt` | Android MediaMetadataRetriever metadata extraction and fallback | AVFoundation / AudioToolbox metadata adapter | Source inspected; platform mapping required; not translated |

| `shared/src/commonMain/kotlin/com/music/bitchord/data/model/PlaylistOrder.kt` | Minimal playlist reorder planning using a longest increasing subsequence | `ios/Sources/Services/ReChordPlaylistOrder.swift` | Algorithm translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/EqualizerCurve.kt` | EQ filter layout, curve construction, log-frequency legacy migration and preamp calculation | `ios/Sources/Services/ReChordEqualizer.swift` | Algorithm translated; parity tests added; Kotlin ties-to-even rounding preserved; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/EqualizerPreset.kt` | Built-in and custom 12-band preset values and matching | `ios/Sources/Services/ReChordEqualizer.swift` | Presets and matching translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/PeakLimiter.kt` | Linked-channel peak limiter attack/release state | `ios/Sources/Services/ReChordEqualizer.swift` | Frame gain algorithm translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/data/listentogether/PartyModels.kt` | Listen Together party wire models and backwards-compatible defaults | `ios/Sources/Services/ReChordPartyModels.swift` | Models translated; missing-key defaults now match Kotlin serialization and explicit nulls remain invalid for non-nullable fields; regression tests added; CI pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/data/model/Models.kt` (queue tier and entry identity) | Queue tier classification and stable queue occurrence identity | `ios/Sources/Services/ReChordSharedModels.swift` | Shared value models translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/data/model/VersionTimeMap.kt` | Map playhead positions between paired track versions | `ios/Sources/Services/ReChordSharedModels.swift` | Segment sorting, mapping and inversion translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/data/settings/TrackAnalysisState.kt` | Automix analysis states and visual data models | `ios/Sources/Services/ReChordTrackAnalysisState.swift` | State and immutable copy helpers translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/AutoMixVisualState.kt` | Artwork transition window, reveal easing and audio-clock extrapolation | `ios/Sources/Services/ReChordAutoMixVisualState.swift` | Timing and state calculations translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/smart/TrackAnalysis.kt` | Stored offline analysis, beat/energy/vocal curves and transition policy value types | `ios/Sources/Services/ReChordTrackAnalysis.swift` | Data models and RMS/level conversion translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/smart/TransitionPolicy.kt` | Confidence-aware transition tiers, vocal overlap, mix-in/out ranking and content-end selection | `ios/Sources/Services/ReChordTransitionPolicy.swift` | Policy algorithms translated; parity tests added; latest CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/smart/TransitionPlanner.kt` (incoming cue helpers) | Incoming mix-in selection, downbeat snapping, cue-depth limit and audible-start fallback | `ios/Sources/Services/ReChordTransitionPlannerSupport.swift` | Incoming cue selection (ranked candidates plus intro/phrase/downbeat fallbacks), downbeat snapping, cue-depth limit, audible-start fallback, outgoing phrase/downbeat alignment, album identity, octave-normalized tempo ratio, unmixable-pair checks and transition value models translated with regression tests; full phrase-plan, WSOLA and end-to-end transition execution algorithms remain outstanding; CI verification pending |
| `shared/src/commonMain/kotlin/com/music/bitchord/playback/smart/AutomixAnalysisSource.kt` | Pin analysis to canonical YouTube Opus rendition | `ios/Sources/Services/ReChordAnalysisSupport.swift` | URI/cache-key rules translated; parity tests added; latest CI verification pending |

| `shared/src/commonMain/kotlin/com/music/bitchord/playback/smart/LoopMix.kt` | Beat-locked loop selection, lyric/vocal cleanliness checks, beat clock and deck position mapping | `ios/Sources/Services/ReChordLoopMix.swift` | Planner, loop scoring, lyrics spans, mask coverage and clock translated; parity tests added; latest CI verification pending. Upstream AGPL-3.0-or-later notice preserved |
| `app/src/main/java/com/music/bitchord/data/AudioFileFormats.kt` | Shared audio, playlist, remote-audio and direct-file extension classification; lossless codec labels | `ios/Sources/Services/ReChordAudioFileFormats.swift` | Extension sets and codec-aware rules translated; parity tests added; CI verification pending |
| `app/src/main/java/com/music/bitchord/data/FastAudioTagReader.kt` (normalization helpers) | ID3 genre cleanup, year/track parsing, ReplayGain validation and Hi-Res classification | `ios/Sources/Services/ReChordTagNormalization.swift` | Pure normalization rules and ID3v1 genre table translated; tests added; binary FLAC/MP3/MP4/DSF/DFF/etc. readers remain unported |
## Completion criteria

A row can move to **Translated and verified** only when:
1. The complete original source unit and its direct dependencies have been inspected.
2. The Swift implementation preserves the original decision logic and edge cases.
3. Kotlin tests or behaviour examples have equivalent Swift tests, including boundary cases.
4. The iOS target builds and the tests pass.
5. Any platform limitation is documented separately from the translated logic.

## Important current truth

The pre-existing Swift player in this repository is not a completed ReChord port. It must not be represented as one. This ledger starts the source-by-source replacement process while preserving the existing Git history for traceability and rollback.
