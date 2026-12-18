# Architecture Notes

## Current state

No upstream application code has been imported. The SwiftUI fallback is a UI and state scaffold. The [feasibility investigation](feasibility-2026-12-18.md) records the source verification results and limits. The actual Voxtrona Gradle configuration remains unavailable.

## Areas to inspect

| Area | Questions |
|---|---|
| Shared core | Which Kotlin modules are platform-independent? |
| UI | Is Compose Multiplatform used, and is an iOS target supported by the current project configuration? |
| Playback | Which playback engine and media APIs are used? |
| Audio processing | Are effects implemented in shared code, native code, or vendor SDKs? |
| Spatial audio | Which features depend on Android-specific APIs or hardware? |
| Storage | How are playlists, artwork, and metadata stored? |
| Licensing | Which dependencies permit iOS use and redistribution? |

## Candidate iOS strategies

### Native SwiftUI

Use SwiftUI for the iOS interface and native Apple media/audio frameworks for platform integration. This offers direct access to iOS capabilities but may require rewriting UI and platform-specific logic.

### Compose Multiplatform

Reuse shared UI only if the upstream project and its dependency versions support an iOS target. Native audio and system integrations may still require Swift/Objective-C interop.

### Hybrid

Keep suitable shared business logic in Kotlin while implementing the iOS interface and system integrations natively. Choose this only after measuring the actual reuse available.

## Decision rule

Do not choose a strategy based on framework branding alone. First inspect the actual Gradle modules, source sets, dependency graph, licence, and current upstream build configuration.
