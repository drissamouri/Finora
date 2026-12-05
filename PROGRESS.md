# Finora release status

## 1.0.0

Finora 1.0.0 is published for Windows, Android, Linux, and macOS with SHA-256 checksums. The Android APK uses the existing upgrade certificate. [Release downloads](https://github.com/drissamouri/Finora/releases/tag/v1.0.0)

| Check | Evidence |
| --- | --- |
| Source analysis and 72 tests | [Source checks](https://github.com/drissamouri/Finora/actions/runs/47477271237) |
| Windows install, startup, encrypted storage and uninstall | [Windows verification](https://github.com/drissamouri/Finora/actions/runs/47477271237) |
| Android APK build and verification | [Android packaging](https://github.com/drissamouri/Finora/actions/runs/47477271238) · [Release verification](https://github.com/drissamouri/Finora/actions/runs/47489238963) |
| Linux and macOS native data restart checks | [Linux and Apple builds](https://github.com/drissamouri/Finora/actions/runs/47477271269) |

The Windows installer is unsigned. The macOS application uses ad-hoc signing. The older Android package identifier and data migration keys preserve existing installations.

## 0.6.0

Finora 0.6.0 packages the Windows installer and the Android APK from the same application source. The installers, checksums, and setup guide are delivered in the release ZIP.

| Check | Evidence |
| --- | --- |
| Dart analysis and 64 Flutter tests | [Source checks](https://github.com/drissamouri/Finora/actions/runs/46331904447) |
| Windows installer, launch and data migration | [Windows release build](https://github.com/drissamouri/Finora/actions/runs/46331904447) |
| Android APK build and native dashboard capture | [Android packaging](https://github.com/drissamouri/Finora/actions/runs/46331904430) |
| Android original signing identity | SHA-256 certificate fingerprint `475a9be594a4fd3bc0ed1b00ce8f1fe2adfaff14579740e4782c760163d92a63` |

The release verification file records both installer checksums and platform test details. [Release process](docs/release-builds.md) · [Changelog](CHANGELOG.md)
