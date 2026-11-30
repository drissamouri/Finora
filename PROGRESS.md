# Finora release status

## 0.6.0

Finora 0.6.0 packages the Windows installer and the Android APK from the same application source. The installers, checksums, and setup guide are delivered in the release ZIP.

| Check | Evidence |
| --- | --- |
| Dart analysis and 64 Flutter tests | [Source checks](https://github.com/drissamouri/Finora/actions/runs/46331904447) |
| Windows installer, launch and data migration | [Windows release build](https://github.com/drissamouri/Finora/actions/runs/46331904447) |
| Android APK build and native dashboard capture | [Android packaging](https://github.com/drissamouri/Finora/actions/runs/46331904430) |
| Android original signing identity | SHA-256 certificate fingerprint `475a9be594a4fd3bc0ed1b00ce8f1fe2adfaff14579740e4782c760163d92a63` |

The release verification file records both installer checksums and platform test details. [Release process](docs/release-builds.md) · [Changelog](CHANGELOG.md)