# Building and delivering Finora

The release workflow runs on GitHub-hosted runners. End users receive installers and do not need a development environment. Keep the repository private unless the owner authorizes publication.

## GitHub Actions

**Finora builds** verifies a push to main and packages the Windows installer. When the repository variable `ANDROID_RELEASE_CONFIGURED` is true, it also packages the signed APK. Use **Actions → Finora builds → Run workflow** to select platforms.

For offline Android signing, use **Finora Android packaging**. It checks the release APK’s version, package label, and ABIs and exports the unsigned payload with its checksums and the Android signing tool. Sign that payload using the existing production identity and verify the resulting certificate. Distribute the signed APK.

The version and Android build number come from pubspec.yaml. Increment both before a new Android release. The jobs verify the Flutter SDK download, use the checked-in dependency lockfile, and run formatting, analysis, unit tests, widget tests, and target integration checks.

The Windows job builds x64 Release, includes the app-local Microsoft C++ runtime, compiles an Inno Setup installer, installs and starts it on a clean runner, and tests uninstallation. The Android job tests production secure storage on an emulator, builds the signed multi-ABI APK, verifies its metadata and signing certificate, and exercises first launch and restart using the installed release APK.

The workflow summary links to private artifacts. Windows and Android outputs are uploaded independently. When both platform jobs succeed, the release workflow also uploads a combined bundle. Artifacts require repository access and expire under their configured retention period.

## First Android signer and recovery

Use one dedicated, long-lived PKCS#12 release keystore for com.glassledger.app. A maintainer can provision it in an authenticated build environment with Java keytool. Use a strong unique password, a release-specific alias, a neutral certificate subject, and sufficient certificate validity for future updates. Confirm the keystore opens and record its public certificate SHA-256 fingerprint. Store the encrypted keystore in the owner's durable vault with its recovery password controlled separately. Check the backup by opening it before the first distribution. Do not reuse an unrelated Android identity or commit the key.

The first signing workflow creates the release keystore on a disposable runner and uploads a separate, encrypted recovery archive before signing. It seals the randomly generated keystore password with RSA-OAEP SHA-256. The paired recovery key is protected by Windows Data Protection API under the provisioning Windows account. The recovery archive is private and expires under the repository's artifact retention policy. Download and verify it promptly, then keep the keystore and a separately protected recovery password in durable owner-controlled storage. Move the recovery credentials to independent protected storage before replacing the Windows account or computer.

The maintainer can run `scripts/ci/verify_android_signing_recovery.ps1` with the extracted recovery directory and protected recovery key on the originating Windows account. PowerShell 7 verifies both archive members, opens the keystore with an ephemeral key handle, and reports the public certificate fingerprint. Compare it with the APK verification record. The script emits no password or private key.

Create a GitHub Actions environment named **release**. Store the base64 encoding of the keystore and its credentials as environment secrets.

| Setting | Kind | Purpose |
| --- | --- | --- |
| ANDROID_KEYSTORE_BASE64 | Secret | Base64 of the durable PKCS#12 file |
| ANDROID_KEYSTORE_PASSWORD | Secret | Keystore password |
| ANDROID_KEY_ALIAS | Secret | Alias of the release signing key |
| ANDROID_KEY_PASSWORD | Secret | Private-key password, usually the same as the keystore password for PKCS#12 |
| ANDROID_SIGNER_SHA256 | Variable | Expected public signing certificate fingerprint |
| ANDROID_RELEASE_CONFIGURED | Repository variable | Set to true only after all signing settings are ready |

Keep recovery material out of chat, logs, the installer bundle, and Git. On the runner, the workflow decodes the keystore into a temporary directory for the signing step and removes it afterward. The job compares the APK certificate against the separately recorded fingerprint. Use the same verified keystore and fingerprint for every update to the first APK.

Preserve the original key for every normal sideloaded update. A lost signing key can prevent in-place upgrades. For a planned key change, validate the Android signing lineage and update behavior on every supported OS version before distribution. If continuity cannot be verified, plan a backup and reinstall migration with affected users before replacing the package.

## Windows signing and data

The Inno Setup installer is currently unsigned. Its Windows verification output records the actual Authenticode status and SHA-256. A future certificate-backed signing step should sign the final installer before the verification and upload steps.

The installer leaves the per-user ledger in roaming application data on uninstall. Android updates preserve app data when the package ID and signing identity match. Android uninstall usually deletes app data. Use a password-encrypted backup to move the ledger between devices.

## Publishing to GitHub Releases

Build the four platform packages from the same Finora version on `main`. Sign the Android build input with the existing release key offline. Record the source commit, Actions run IDs, and SHA-256 hashes of the four verified files in `releases/v<version>.json`. Use the manifest fields `source`, `windowsRun`, `androidRun`, `desktopRun`, and `sha256` (keyed by download filename).

Commit the APK's Git binary delta as `releases/v<version>-android.patch` with paths `a/Finora.apk` and `b/Finora.apk`. The publish workflow reconstructs and verifies the signed APK from the original build input, checks all four hashes, and publishes the version to GitHub Releases. The signing key remains on the signing machine.

