# GlassLedger release plan

1. Preserve the existing app in Git and verify the finance, storage, and UI tests.
2. Add app locking and dated currency conversion while preserving prior ledgers and backups.
3. Use GitHub-hosted Windows and Ubuntu runners for release builds. Pin Flutter and verify its archive. Require the Android release signing identity and expected certificate digest.
4. Build and test the Windows installer. Build the Android APK, check its signature and metadata, and install and exercise it on an emulator.
5. Assemble the release after both runners verify their outputs. Deliver through GitHub Actions artifacts. Public publication requires separate authorization.
