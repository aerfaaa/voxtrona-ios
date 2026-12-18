# iOS Porting Roadmap

See the [feasibility investigation](feasibility-2026-12-18.md) for the evidence and build results. The roadmap remains conditional on obtaining the original source and its licence.

## Phase 0 — Upstream due diligence

- [ ] Obtain the official Voxtrona Android source repository. The cached public repository listing contains the website.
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

- The original Android source and its licence remain unverified.
- The fallback has an XcodeGen specification. An Apple build environment is still required.
- Feature parity and proprietary audio licensing remain unknown.
