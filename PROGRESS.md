# GlassLedger release status

## Application

The 0.2.0 source preserves the existing offline modules and moves the ledger to schema 4. It adds optional PIN protection and inactivity locking, dated manual exchange rates, combined balance and activity reports, and separately recorded amounts for cross-currency transfers. The first launch starts with an empty ledger.

Accounts, entries, splits, reconciliations, budgets, goals, recurring rules, calendar, manual investments, forecasts, debt estimates, and reports use the persisted ledger or labeled user-supplied forecast inputs. CSV import previews entries and skips duplicates. JSON and CSV exports and password-encrypted backup and restore are available.

## Local verification

- Flutter 3.50.1 with its locked dependencies resolved successfully. Flutter Analyzer reported no issues, and 39 unit and widget tests passed.
- The tests cover transfer accounting, dated currency reporting, migration, encrypted database reopen, PIN gating and retry delays, CSV duplicate detection, authenticated backup restore, and mobile and desktop layouts.
- Actionlint accepted the GitHub Actions workflow. PowerShell, Python, and Android XML source checks passed.
- Android and Windows native builds, device integration, installer runs, and final artifact verification require a successful GitHub Actions run. A workflow definition is not release evidence.

## Release delivery

The workflow uploads the Windows and Android products only after their respective native build and verification steps succeed. A combined release is uploaded when both platform jobs complete. Android requires the long-lived signing key and its pin. The [release workflow documentation](docs/release-builds.md) describes the configuration and verification.

## Current product limits

- Biometrics, operating-system reminders, receipt attachments, PDF exports, and cross-device synchronization are unavailable.
- Exchange rates are entered manually. The app uses direct or inverse dated pairs. Currency-specific budgets and tools stay in their own currency.
- Bulk operations, advanced goal scheduling and reallocation, merchant rules, and automatic recurring posting remain outside the current scope.
