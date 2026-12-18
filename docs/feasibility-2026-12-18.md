# Voxtrona iOS feasibility

## Verdict

No build of the original Voxtrona app can currently be produced from the source we could verify. The public developer profile identifies the app, but its Android source and build configuration could not be obtained. This leaves the presence of an upstream iOS target unknown. There is no verified iOS target to invoke for either simulator or device.

The existing SwiftUI fallback remains intact. It has an iOS application specification in `project.yml` and a UI/state scaffold in `ios/Sources`. It does not play audio. The Windows host cannot generate or compile it with the Apple toolchain. No successful iOS build is claimed.

## Source verification

Investigation date 18 December 2026, Singapore time.

| Evidence | Finding |
| --- | --- |
| [Developer profile](https://github.com/MrHyperIon101) | Identifies Voxtrona Music as a Kotlin / Jetpack Compose Android app. |
| [Cached Voxtrona repository listing](https://github.com/MrHyperIon101/voxtrona) | Lists a Next.js website with `package.json`, `src`, `public` and TypeScript configuration. Its README explicitly labels the repository as the website. It lists no Gradle wrapper, settings file or Android module. |
| Live GitHub API and Git clone | The repository endpoint returned 404 and cloning failed. The current public repository list did not contain `voxtrona`. The cached listing cannot establish the current contents or licence of the Android app. |
| [Official Voxtrona FAQ](https://www.voxtrona.in/support/faq) | Describes Kotlin Multiplatform and Compose Multiplatform, shared code and a desktop GStreamer engine. These are product statements, not inspected Gradle declarations. |
| [Google Play listing](https://play.google.com/store/apps/details?id=com.voxtrona.music) | Identifies the shipped Android package as `com.voxtrona.music`. |
| [SimpMusic](https://github.com/MrHyperIon101/SimpMusic) | Separate developer-associated project, also linked in its README to `maxrave-dev/SimpMusic`. Its application ID is `com.maxrave.simpmusic`. No evidence establishes it as Voxtrona's source. |

The cached website README mentions MIT, but the listed root did not show a LICENSE file. This is insufficient permission to copy the Android application, assets or audio engine. Obtain the actual repository, revision, licence and third-party notices from the developer before importing anything. No upstream code or assets are included here.

## Gradle and dependency audit

The actual Voxtrona Gradle files, dependency versions, source sets and native libraries were unavailable. Consequently Kotlin targets, Compose plugin versions, framework exports, iOS app entry points, and the actual implementations of the features below remain unverified.

As a separate lead, [SimpMusic's inspected revision](https://github.com/MrHyperIon101/SimpMusic/tree/bc178c808af30fccf039d5970f5ea5a33fe45395) is `bc178c808af30fccf039d5970f5ea5a33fe45395`. Its `settings.gradle.kts` includes `app`, `kotlinYtmusicScraper`, `spotify`, `lyricsProviders`, `aiService`, `ffmpeg-kit` and modules under a MediaServiceCore submodule. The app applies the Android application and Kotlin Android plugins, enables Compose, and uses AndroidX Compose BOM 2025.06.01. The version catalog specifies Kotlin 2.1.20, AGP 8.10.1 and Media3 1.7.1. The app declares Media3 ExoPlayer/session, Room and DataStore. The inspected app and listed local module scripts do not declare iOS targets or Compose Multiplatform. Its LICENSE contains GPLv3. These observations concern SimpMusic only. Its submodule contents were not fetched and it was not built. It is not an authorized substitute for Voxtrona.

The following matrix maps **advertised Voxtrona features** to likely implementation work. The Android column lists platform integrations to look for when the source becomes available. It does not assert those dependencies are present in Voxtrona.

| Area | Android dependency to verify | iOS work |
| --- | --- | --- |
| Playback and background media | Media3/ExoPlayer, media session, foreground service, audio focus | AVPlayer for supported streams or AVAudioEngine for a suitable decoded audio pipeline. Configure AVAudioSession playback and background audio mode, interruptions, route changes, MPNowPlayingInfoCenter and MPRemoteCommandCenter. |
| Library and files | MediaStore, content URIs, Android permissions, download storage | Files picker/import and app sandbox; handle scoped access for files opened in place. Evaluate MediaPlayer's MPMediaLibrary separately for accessible device-library items. Protected music may not expose raw audio. |
| Networking and metadata | Ktor/OkHttp, JSON, provider clients, JVM-only parsers | Retain compatible common Kotlin models and parsing where proven. Use an iOS-compatible HTTP engine or URLSession. Verify service terms, supported APIs and rights for streaming, lyrics, artwork and downloads. |
| Storage | Room, SQLite, DataStore, Android paths | Assess multiplatform versions and supported drivers against the actual dependency versions. Otherwise implement persistence with SQLite or native storage and keep schema migrations explicit. |
| EQ and effects | Android audio effects, JNI/NDK or vendor libraries | AVAudioUnitEQ and AVAudioEngine can support a new effects graph for suitable audio sources. Validate format, latency, clipping and real-time processing. Crossfade and Automix require independent implementation and testing. |
| Spatial and vendor audio | Android spatializer, head tracking, vendor SDKs | Evaluate Apple-supported spatial playback and supported headphone motion APIs on devices. Dolby/Dirac features require vendor terms and compatible SDKs. No equivalence or licence is established. |
| UI and system features | Android-only Compose APIs, activity, services, widgets and resources | Share portable Compose screens if the real source uses compatible libraries. Replace Android integrations with iOS entry points, lifecycle, resources, background modes and WidgetKit where needed. |

## Build results and requirements

The host is Windows 11. The following commands were attempted in PowerShell and both failed because the command was not found.

```text
xcodegen generate
xcodebuild -project VoxtronaIOS.xcodeproj -scheme VoxtronaIOS -sdk iphonesimulator build
```

`xcodebuild -version` was also unavailable. No generated Xcode project, simulator build or signed device build was produced. Installing Gradle or a JDK on Windows cannot supply Apple's SDK or simulator. Kotlin/Native can produce some Apple-target klib artifacts on Windows without cinterop, but final Apple binaries require macOS.

Use a Mac with a compatible Xcode installation, selected command-line tools and iOS SDK. Install XcodeGen for the existing fallback spec. Install a compatible JDK and use the upstream Gradle wrapper if a verified KMP project becomes available. For simulator testing install an iOS simulator runtime. For a physical iPhone use a compatible device, an Apple account/team, unique bundle ID and a development provisioning profile. Enable Developer Mode when required by the device. App Store distribution has separate membership and review requirements.

On the Mac, from this repository, generate the fallback project with `xcodegen generate`, list schemes with `xcodebuild -list -project VoxtronaIOS.xcodeproj`, and list destinations with `xcodebuild -showdestinations -project VoxtronaIOS.xcodeproj -scheme VoxtronaIOS`. Build using an installed simulator destination. For a device, configure Signing & Capabilities in Xcode and select the connected iPhone. These steps remain untested here.

## Reuse and shortest realistic path

There is no defensible percentage of reusable Voxtrona code without its source. No source has been imported. If the developer provides licensed KMP code with working iOS-compatible dependencies, portable models, state, business rules, serialization and Compose UI are candidates. Android services, playback, file access, platform UI calls and native libraries need adapters or replacements. C/C++ DSP is reusable only if source, licence, dependencies and Apple toolchain support permit it.

1. Obtain the official Android source revision and licence from the developer. Inspect Gradle settings, version catalog, source sets, transitive dependencies, native build scripts and any vendor terms.
2. If an iOS target exists, build its simulator framework and app on a Mac, then build for an iPhone with signing. Record commands, versions and errors.
3. If the project is Android-only, create a small KMP shared module for demonstrably portable logic. Add `iosArm64()` and `iosSimulatorArm64()`, framework outputs and iOS implementations of platform interfaces. Move compatible Compose screens into common code only as needed. Host them from a native iOS application via `ComposeUIViewController` if appropriate.
4. Wire one local audio file through playback, seek, background audio and system controls. Then add library persistence and an authorized metadata source. Add EQ, crossfade, lyrics and other features incrementally, testing audio on physical hardware.
5. If source or permissions remain unavailable, retain the existing SwiftUI scaffold and implement a separately designed local player using Apple APIs. This is the shortest available fallback, with no claim of upstream code reuse.

## References

- [Kotlin/Native supported targets and hosts](https://kotlinlang.org/docs/native-target-support.html)
- [Compose native entry points](https://kotlinlang.org/docs/multiplatform/compose-multiplatform-entry-points.html)
- [KMP iOS integration](https://kotlinlang.org/docs/multiplatform/multiplatform-ios-integration-overview.html)
- [Apple media playback configuration](https://developer.apple.com/documentation/avfoundation/configuring-your-app-for-media-playback)
- [AVAudioEngine](https://developer.apple.com/documentation/avfaudio/avaudioengine) and [AVAudioUnitEQ](https://developer.apple.com/documentation/avfaudio/avaudiouniteq)
- [Remote commands](https://developer.apple.com/documentation/mediaplayer/handling-external-player-events-notifications)
- [Document access](https://developer.apple.com/documentation/uikit/providing-access-to-directories)
- [Running on simulated and physical devices](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
