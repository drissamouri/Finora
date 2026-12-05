# Release notes

## 1.0.0

- Redesigned the dashboard with lavender glass on mobile, a translucent light desktop theme, and charcoal panels with area charts in dark mode.
- Moved Android's More and Add transaction controls to the right. Subscriptions remains in the bottom bar.
- Added keyboard navigation across the workspace and a shortcut list accessible with F1.
- Added an offline Privacy Policy and Terms of Service in English and Arabic under Settings.

## 0.9.0

- Dashboard cards resize with the window and show potential savings over 3, 6, and 12 months.
- Windows rounds the restored app window.
- Add transaction opens from Dashboard. Android puts it at the bottom left, with More at the top left and Subscriptions in the bottom bar.
- Settings includes a PayPal support link.

## 0.8.0

- Goal contributions reduce the combined balance on the dashboard. Goal savings appear in Goals and can be withdrawn to an eligible account.
- The Left this month card lists all active accounts in their own currencies.
- Settings credits Driss Amouri and links to his GitHub profile.
- Added Linux, macOS, and iOS builds from the same source as Windows and Android.

## 0.7.0

- Added Arabic with right-to-left layouts. Switch between English and Arabic during setup, at the PIN lock screen, or in Settings.
- Added Arabic-Indic digit support for amounts and PINs.
- Removed the Projected savings section from Analytics. Cash flow remains available.

## 0.6.0

- Added a Transfers tab with monthly schedules, posted transfers, and transfer creation.
- Updated Dashboard to show one month-end projection per active account and the combined current net worth.
- Allowed earlier first contribution dates for funded goals while preserving previously recorded transfers.
- Updated account and backup wording, introduced the rising F mark, and applied Mint and Sky blue to app surfaces.
- Delivered the shared improvements from 0.5.0 for Android.

## 0.5.0

- Integrated the Windows title bar, search, and native window controls into the app.
- Renamed the Windows install directory and executable to Finora and added migration for existing encrypted data.
- Corrected calendar-month forecasts, added goal editing and progress, and added confirmed subscription deletion and a reset action.

## 0.2.0

- Added an optional app PIN, persistent retry delay, inactivity lock, and background locking.
- Added dated exchange rates, combined reporting, and independently recorded amounts for cross-currency transfers. Existing ledgers and backups migrate to schema 4.
- Added Windows installer packaging, Android release signing verification, and a GitHub-hosted release workflow.
- Added an integration test that writes and reopens an isolated encrypted ledger using the operating system's credential store.

See [verification status](PROGRESS.md) for the actual build and installation results.

## 0.1.0

- Added offline financial accounts and transactions, budgets, savings goals, interactive charts, forecasting, recurring payments, calendar, debts, manual investments, and reports.
- Added encrypted SQLite and backups, CSV import with preview and duplicate review, and CSV and JSON exports.
