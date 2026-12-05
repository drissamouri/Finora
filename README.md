<img src="assets/brand/finora-mark.svg" width="84" height="84" alt="Finora rising F mark">

# Finora

Finora is an offline personal finance app by Driss Amouri. Track where your money is today, what is due this month, and how much you can save next. [GitHub profile](https://github.com/drissamouri)

## Install

- **Windows 10 or 11, x64.** Run `Finora-Setup.exe`. The installer includes the app runtime.
- **Android 7 or later.** Open `Finora.apk` on your phone. To keep existing data, install it over the previous Finora version signed with the same release key.
- **Linux x64.** Extract `Finora-Linux-x64.tar.gz` and run `./finora` from the extracted directory. The app uses GTK 3, libsecret, and a running desktop keyring.
- **macOS.** Extract `Finora-macOS.zip` and open `Finora.app`. The hosted build uses local code signing. Public distribution requires Developer ID signing and notarization.
- **iPhone and iPad.** The iOS device build needs Apple signing and a provisioning profile for installation.

See GitHub Releases for platform downloads and SHA-256 checksums. [GitHub Releases](https://github.com/drissamouri/Finora/releases) · [Changelog](CHANGELOG.md)

## Screenshots

Windows screenshots come from the running app. The Android preview renders Finora at phone dimensions. All previews use sample accounts.

| Windows, light | Windows, dark |
| --- | --- |
| ![Finora Windows dashboard in light mode](docs/screenshots/windows-dashboard.webp) | ![Finora Windows dashboard in dark mode](docs/screenshots/windows-dark.webp) |

<img src="docs/screenshots/android-dashboard.webp" width="280" alt="Finora Android dashboard with monthly balances and the Transfers tab">

## What you can do

- **Dashboard.** See the combined account balance after goal funding and estimated month-end balances for every active account.
- **Transactions and transfers.** Record one-time or monthly income, expenses, and transfers. The Transfers tab shows monthly schedules and posted transfers by month.
- **Goals.** Choose a funding account, amount, and first contribution date. Track progress and return saved funds to an eligible account.
- **Subscriptions and analytics.** Track renewals and forecast savings and available cash over the next 1, 3, 6, or 12 calendar months.
- **Data and appearance.** Change the reporting currency, enter dated exchange rates, switch light or dark mode and accent colors, import or export data, and create encrypted backups.

## Local data

The Privacy Policy and Terms of Service are available offline in Settings in English and Arabic. [Privacy Policy](PRIVACY.md) · [Terms of Service](TERMS.md)

On a keyboard, use Tab and Shift+Tab to move focus, Enter or Space to activate controls, and F1 for the shortcut list.

New installations start with no financial records. Finora uses encrypted SQLite and stores the database key in the operating system’s secure storage. Backups are password encrypted. Scheduled transactions post when the app opens or resumes, and you can turn off **Repeat monthly** for a one-time entry. [Data protection](docs/security.md)

## Build and verify

The project uses Flutter 3.50.1 and Dart 3.14. From the repository root, run `flutter pub get --enforce-lockfile`, `flutter analyze`, and `flutter test`. Platform packaging and screenshot capture run on hosted Windows and Android runners. [Architecture](docs/architecture.md) · [Release builds](docs/release-builds.md) · [Flutter runner license](docs/flutter-runner-license.txt)
