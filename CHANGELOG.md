# Release notes

## 0.2.0

- Added an optional app PIN, persistent retry delay, inactivity lock, and background locking.
- Added dated exchange rates, combined reporting, and independently recorded amounts for cross-currency transfers. Existing ledgers and backups migrate to schema 4.
- Added Windows installer packaging, Android release signing verification, and a GitHub-hosted release workflow.
- Added an integration test that writes and reopens an isolated encrypted ledger using the operating system's credential store.

See [verification status](PROGRESS.md) for the actual build and installation results.

## 0.1.0

- Added offline financial accounts and transactions, budgets, savings goals, interactive charts, forecasting, recurring payments, calendar, debts, manual investments, and reports.
- Added encrypted SQLite and backups, CSV import with preview and duplicate review, and CSV and JSON exports.
