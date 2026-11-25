# Security and data handling

GlassLedger opens its local SQLite file in the platform application support directory. It generates a random 256-bit secret and stores it through Flutter Secure Storage. Drift opens SQLite3MultipleCiphers with ChaCha20 and checks for cipher availability before reading. A missing key on an existing ledger stops initialization. Android automatic app backup is disabled because the key is device-bound.

The optional app PIN uses a salted Argon2id verifier in OS secure storage. Retry delays persist across launches. When enabled, the app locks on startup, on leaving the foreground, and after the configured inactivity interval. Locking hides the ledger and blocks focus and interaction while preserving open edits for reauthentication. Windows uses a per-user, per-session single-instance lock. Android suppresses task previews. On older Android releases that also blocks screenshots and screen casting. The app PIN controls access to the interface. At-rest encryption uses an independent key.

Portable backups use an independent password. PBKDF2-HMAC-SHA-256 with 600,000 iterations and a random 16-byte salt derives the backup key. AES-256-GCM authenticates and encrypts the versioned payload. Authentication, version checks, and record validation happen before transactional replacement. Older backups restore into the current schema. Schema 4 adds dated exchange rates and the destination amount on cross-currency transfers.

CSV and JSON exports are readable files. Encrypted backup and export are user-initiated. The app has no backend, required sign-in, tracking SDK, ads, or cloud synchronization.

Use the release verification record for evidence of the actual platform runs. Biometrics and protected receipt storage are unavailable. An unlocked OS session, malware, and memory access can defeat the local interface gate. [Drift encryption documentation](https://drift.simonbinder.eu/platforms/encryption/)
