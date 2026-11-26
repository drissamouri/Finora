# Finora

Finora is an offline personal finance app for Windows and Android. It includes accounts, income, expenses, transfers, goals, subscriptions, savings projections, reports, and encrypted backups. New ledgers start empty.

## Installation

The **Finora-Release** package contains **Finora-Setup.exe**, **Finora.apk**, and installation instructions. It installs without a development toolkit. See [release status](PROGRESS.md) and [release build instructions](docs/release-builds.md).

## Ledger and privacy

Finora stores amounts in integer minor units. New income, expenses, and transfers default to monthly recurrence. Turn off **Repeat monthly** to save a one-time entry. Finora posts due automatic entries when it opens or resumes. The **Scheduled transactions** menu inside Transactions lets you pause or resume a schedule. Existing manual schedules can be recorded when due.

New goals move funds from the chosen source to a dedicated savings account inside the ledger. Scheduled contributions stop at the target and skip months with insufficient funds. Analytics projects scheduled income and spending and estimates how much remains after funding goals over the next 1, 3, 6, and 12 months.

Enter dated exchange rates in Settings. Combined balances use the report date, recorded income and expenses use their posting dates, and projections use the rates available today. Missing rates leave the affected totals unavailable.

Use **Settings → Data and backups** to preview/import a CSV, export data, or make a password-encrypted backup. A restore replaces the ledger in one transaction. See [data protection](docs/security.md) for details.

## Source maintenance

The repository targets Flutter 3.50.1 and Dart 3.14. Use the [GitHub-hosted build process](docs/release-builds.md) to verify and package native releases. The source includes the generated Drift schema, package lockfile, platform runners, checks, and integration tests. The Android label, Windows product resources, and palette are configurable. [Flutter runner license](docs/flutter-runner-license.txt)
