# GlassLedger

GlassLedger is an offline personal finance app for Windows and Android. It includes separate accounts, transaction tracking, budgets, savings goals, recurring payments, forecasts, debt estimates, a manual investment portfolio, reports, and encrypted backups. Real ledgers start empty.

## Installation

Use the verified **GlassLedger-Release** artifact from the successful GitHub Actions build. It contains **GlassLedger-Setup.exe**, **GlassLedger.apk**, and plain-language installation instructions. End users do not need a software development kit. See [release status](PROGRESS.md) for verified availability and [release build instructions](docs/release-builds.md) for the maintained source workflow.

## Ledger and privacy

Money is stored in integer minor units. An owned transfer posts separate amounts to its two accounts, loan principal reduces cash and the amount owed, and refunds offset expenses. Goal allocations are virtual. Recurring transactions are recorded when confirmed.

Enter dated exchange rates in Settings. Combined balances use the report date. Income and expense conversions use their posting dates. Missing rates leave the affected totals unavailable. Account views retain their native amounts, and budgets, debt tools, and available-to-spend estimates retain their currency-specific amounts.

Use **Settings → Data and backups** to preview/import a CSV, export data, or make a password-encrypted backup. A restore replaces the ledger in one transaction. See [data protection](docs/security.md) for details.

## Source maintenance

The repository targets Flutter 3.50.1 and Dart 3.14. Use the [GitHub-hosted build process](docs/release-builds.md) to verify and package native releases. The source includes the generated Drift schema, package lockfile, platform runners, checks, and integration tests. The Android label, Windows product resources, and palette are configurable. [Flutter runner license](docs/flutter-runner-license.txt)
