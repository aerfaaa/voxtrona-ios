# iOS Porting Roadmap

This roadmap is provisional. Update it only when findings are verified against the upstream source and Apple platform documentation.

## Phase 0 — Upstream due diligence

- [ ] Locate the official Voxtrona source repository.
- [ ] Verify the repository owner and that it is the upstream project.
- [ ] Read the exact licence and any third-party notices.
- [ ] Check whether iOS support or an iOS target already exists.
- [ ] Record the upstream commit/tag inspected.
- [ ] Identify build instructions and supported Kotlin/Compose versions.

**Gate:** Do not import upstream code until its licence permits the intended use.

## Phase 1 — Architecture and dependency audit

- [ ] Map shared Kotlin modules and Android-only modules.
- [ ] Identify UI framework dependencies and platform-specific APIs.
- [ ] Audit playback engine, codecs, audio effects, and metadata handling.
- [ ] Audit spatial audio, head tracking, and HRTF implementation.
- [ ] Identify proprietary SDKs, entitlements, and redistribution restrictions.
- [ ] Produce an iOS replacement matrix.

## Phase 2 — iOS foundation

- [ ] Choose native SwiftUI, Compose Multiplatform, or a hybrid approach based on the audit.
- [ ] Create an iOS app target on macOS with Xcode.
- [ ] Establish app architecture and platform abstraction boundaries.
- [ ] Add automated build and test checks where practical.

## Phase 3 — Minimum viable player

- [ ] Browse and select local or supported library content.
- [ ] Implement playback, pause, seek, and queue.
- [ ] Handle audio session interruptions and background playback.
- [ ] Display metadata and artwork.
- [ ] Test supported formats and output quality on physical devices.

## Phase 4 — Advanced audio

- [ ] Evaluate iOS-supported spatial audio APIs and device capabilities.
- [ ] Prototype head tracking where supported.
- [ ] Evaluate HRTF processing and performance.
- [ ] Document which branded technologies require vendor SDKs, certification, or licences.
- [ ] Avoid marketing unsupported equivalence to Dolby, DTS, THX, or other proprietary systems.

## Phase 5 — Release readiness

- [ ] Review upstream and third-party licence obligations.
- [ ] Add privacy disclosures and permission rationale.
- [ ] Test across supported iOS versions and devices.
- [ ] Configure signing securely outside the repository.
- [ ] Document installation and distribution limitations.

## Current blockers

- Upstream source and licence have not yet been verified.
- No iOS build environment or Xcode project has been established.
- Feature parity and proprietary audio licensing remain unknown.
