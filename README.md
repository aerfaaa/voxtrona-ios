# Voxtrona iOS

A community-led investigation into the feasibility of bringing Voxtrona Music to iOS.

> **Status: Research / pre-port.** This repository is not affiliated with or endorsed by the Voxtrona developers. No upstream source code is included at this stage.

## Goals

- Inspect the upstream project's source code, architecture, and licence.
- Identify components that can legally and technically be reused.
- Design an iOS application target and replace Android-only integrations where needed.
- Evaluate audio playback, lossless formats, spatial audio, and device capabilities on iOS.
- Document what works, what needs replacement, and what is blocked by proprietary SDKs or licensing.

## Important

Do not copy, redistribute, or modify upstream code or assets until its repository, licence, and contribution terms have been verified. A public repository is not automatically open-source. Preserve all required copyright and licence notices.

This project may need to become a clean-room reimplementation if upstream code is unavailable or incompatible with the intended distribution.

## Repository layout

```text
docs/       Research, architecture notes, and porting roadmap
android/    Android-specific investigation and compatibility notes
shared/     Candidate cross-platform/shared code (only after licence review)
ios/        iOS app target and platform-specific implementation
```

Directories will be added as implementation begins.

## Development principles

1. Verify facts against upstream source and official platform documentation.
2. Keep platform-specific code isolated behind clear interfaces.
3. Do not claim support for audio formats or spatial features until tested on real devices.
4. Track proprietary dependencies, entitlements, and licensing constraints explicitly.
5. Keep credentials, signing certificates, and private keys out of Git.

## Building

There is no buildable iOS target yet. iOS builds require macOS, Xcode, and an appropriate Apple development setup.

## Project status

See [the porting roadmap](docs/ios-porting-roadmap.md) and [architecture notes](docs/architecture.md).
