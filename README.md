<img src="assets/brand/finora-mark.svg" width="84" height="84" alt="Finora rising F mark">

# Finora

Finora is an offline personal finance app for Windows and Android. Track where your money is today, what is due this month, and how much you can save next.

## Install

- **Windows 10 or 11, x64.** Run `Finora-Setup.exe`. The installer includes the app runtime.
- **Android 7 or later.** Open `Finora.apk` on your phone. To keep existing data, install it over the previous Finora version signed with the same release key.

The release bundle includes both installers, release notes, and SHA-256 checksums. [Release status](PROGRESS.md) · [Changelog](CHANGELOG.md)

## Screenshots

Captured on Windows and on an Android emulator with sample accounts.

| Windows, light | Windows, dark |
| --- | --- |
| ![Finora Windows dashboard in light mode](docs/screenshots/windows-dashboard.webp) | ![Finora Windows dashboard in dark mode](docs/screenshots/windows-dark.webp) |

<img src="docs/screenshots/android-dashboard.webp" width="280" alt="Finora Android dashboard with monthly balances and the Transfers tab">

## What you can do

- **Dashboard.** See combined net worth and estimated month-end balances for each active account.
- **Transactions and transfers.** Record one-time or monthly income, expenses, and transfers. The Transfers tab shows monthly schedules and posted transfers by month.
- **Goals.** Choose a funding account, amount, and first contribution date. Edit goals and follow progress and estimated completion.
- **Subscriptions and analytics.** Track renewals and forecast savings and available cash over the next 1, 3, 6, or 12 calendar months.
- **Data and appearance.** Change the reporting currency, enter dated exchange rates, switch light or dark mode and accent colors, import or export data, and create encrypted backups.

## Local data

New installations start with no financial records. Finora uses encrypted SQLite and stores the database key in the operating system’s secure storage. Backups are password encrypted. Scheduled transactions post when the app opens or resumes, and you can turn off **Repeat monthly** for a one-time entry. [Data protection](docs/security.md)

## Build and verify

The project uses Flutter 3.50.1 and Dart 3.14. From the repository root, run `flutter pub get --enforce-lockfile`, `flutter analyze`, and `flutter test`. Platform packaging and screenshot capture run on hosted Windows and Android runners. [Architecture](docs/architecture.md) · [Release builds](docs/release-builds.md) · [Flutter runner license](docs/flutter-runner-license.txt)
