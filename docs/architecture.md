# GlassLedger architecture and delivery plan

GlassLedger is a local-first Flutter app for Android and Windows. The app uses Riverpod for repository injection and reactive read models, go_router for adaptive navigation, Drift for typed SQLite queries and migrations, and FL Chart for interactive data visualizations.

## First vertical slice

1. Generate Android and Windows runners. Set up the graphite glass theme, adaptive navigation, and initial account setup.
2. Implement exact minor-unit arithmetic and a ledger model with signed balances. A liability balance is negative when money is owed. Transfers, savings movements, and principal payments carry two equal and opposite postings in the same currency.
3. Persist accounts, categories, transactions, splits, budgets, goals, and preferences in SQLite through Drift. Enforce foreign keys and transactional changes. Use stable UUIDs, timestamps, and a versioned schema.
4. Read the dashboard, account history, transaction list, and spending categories from the same reactive ledger. Exercise the brief's 5,000 / 3,000 / 80 / 500 acceptance scenario.
5. Verify persistence, mobile and desktop layouts, and supported builds before moving to advanced data flows.

## Next slices

Add budgeting and goal management, then recurrence, debt and forecasts. Extend the same transaction types and calculations through analytics and reports. Add portable encrypted backups and restore validation, then verify release behavior on both platforms. Introduce external synchronization only with an authenticated backend and explicit consent.

## Data and security decisions

Money uses integers. Calculations keep currency totals separate until an explicit exchange-rate model is implemented. Goal allocations are virtual. Category splits affect categorization once and leave account posting amounts unchanged. A budget and goal each carry their own currency.

Use the SQLite3MultipleCiphers native asset and OS-backed key storage for the production database. Initialization must fail closed if encryption is unavailable. Financial state stays off the network. Tests can inject a separate database without platform credentials.

## Visual design

Deep navy is the default canvas. Periwinkle is reserved for actions and selected states, with emerald for inflows and coral for outflows. Translucency is concentrated on navigation and cards, with an opaque mode for stronger contrast. Wide layouts use a floating sidebar and two dashboard columns. Compact layouts use bottom navigation and vertically stacked cards.

