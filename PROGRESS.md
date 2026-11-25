# GlassLedger release status

## Application

The 0.2.0 source preserves the existing offline modules and moves the ledger to schema 4. It adds optional PIN protection and inactivity locking, dated manual exchange rates, combined balance and activity reports, and separately recorded amounts for cross-currency transfers. The first launch starts with an empty ledger.

Accounts, entries, splits, reconciliations, budgets, goals, recurring rules, calendar, manual investments, forecasts, debt estimates, and reports use the persisted ledger or labeled user-supplied forecast inputs. CSV import previews entries and skips duplicates. JSON and CSV exports and password-encrypted backup and restore are available.

## Local verification

- Flutter 3.50.1 with its locked dependencies resolved successfully. Flutter Analyzer reported no issues, and 39 unit and widget tests passed.
- The tests cover transfer accounting, dated currency reporting, migration, encrypted database reopen, PIN gating and retry delays, CSV duplicate detection, authenticated backup restore, and mobile and desktop layouts.
- Actionlint accepted the GitHub Actions workflow. PowerShell, Python, and Android XML source checks passed.

## Native verification

- Windows x64 passed the platform integration test and the packaged install, two launches, encrypted local storage check, and uninstall. The uninstall preserved the ledger. The installer is unsigned. [Windows build](https://github.com/drissamouri/Finora/actions/runs/45645844792)
- Android passed native encrypted-ledger integration on an API 35 emulator. [Android integration run](https://github.com/drissamouri/Finora/actions/runs/45664533780)
- The signed Android APK passed signature and package metadata checks, installation, onboarding with an opening balance, force-stop, and a relaunch that displayed the saved balance on an API 35 emulator. [Android signing run](https://github.com/drissamouri/Finora/actions/runs/45675567984) · [Android APK verification](https://github.com/drissamouri/Finora/actions/runs/45686750084)

## Release delivery

The 0.2.0 installers are downloadable from the private Windows build and Android verification runs. The release includes nontechnical installation instructions and SHA-256 verification records. The production Android signing backup was recovered locally and its certificate matched the APK. Future Android runs use the same signing key, configured in the private GitHub Actions release environment. The [release workflow documentation](docs/release-builds.md) describes the configuration and verification.

## Current product limits

- Biometrics, operating-system reminders, receipt attachments, PDF exports, and cross-device synchronization are unavailable.
- Exchange rates are entered manually. The app uses direct or inverse dated pairs. Currency-specific budgets and tools stay in their own currency.
- Bulk operations, advanced goal scheduling and reallocation, merchant rules, and automatic recurring posting remain outside the current scope.
