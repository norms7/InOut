# InOut — Flutter MVC Folder Structure & Security Design

---

## 1. Production Flutter MVC Folder Structure

All layers follow **SOLID**, **DRY**, Dependency Injection (via `AppScope` / constructor injection), and strict separation between UI, business logic, SQLite, and Supabase API calls.

```text
flutter_app/lib/
├── main.dart                                # DI composition root, ThemeMode listener, _AppRouter
├── config/
│   ├── env_config.dart                      # SUPABASE_URL & SUPABASE_ANON_KEY via String.fromEnvironment
│   └── app_constants.dart                   # Sync intervals, backoff limits, 14-day offline cap, min budget
├── core/
│   ├── errors/
│   │   ├── app_exception.dart               # Sealed exceptions: Auth, Network, Conflict, Validation, Storage
│   │   └── error_mapper.dart                # Maps PostgrestException / DatabaseException -> safe AppException
│   ├── money/
│   │   └── money.dart                       # Integer centavos value utilities (parsing & ₱ formatting)
│   ├── security/
│   │   ├── crypto_key_service.dart          # Generates & retrieves 256-bit SQLCipher key via Keystore/Keychain
│   │   ├── secure_storage_service.dart      # flutter_secure_storage wrapper + Supabase LocalStorage adapter
│   │   ├── biometric_pin_service.dart       # local_auth biometrics + salted PBKDF2 6-digit PIN verification
│   │   └── log_sanitizer.dart               # Redacts JWTs, emails, and monetary values from logs
│   └── utils/
│       ├── uuid_generator.dart              # RFC4122 UUIDv4 generation
│       ├── formatters.dart                  # Existing currency & date formatters powered by Money
│       └── validators.dart                  # Email, password strength, centavo amount, wallet & category rules
├── models/
│   ├── user_model.dart                      # UserProfileModel, UserSettingsModel (SQL/JSON mappers, version)
│   ├── wallet_model.dart                    # WalletModel (centavos balances, theme, syncStatus, version)
│   ├── category_model.dart                  # CategoryModel (id, name, kind, iconKey, isSystem)
│   ├── budget_category_model.dart           # BudgetCategoryModel + live monthly usage projection
│   ├── transaction_model.dart               # TransactionModel (amountCentavos, transferGroupId, syncStatus)
│   └── sync_mutation_model.dart             # SyncMutationModel (clientMutationId, operation, payload, retry)
├── data_sources/
│   ├── local/
│   │   ├── local_database_manager.dart      # Per-user SQLCipher DB opener, PRAGMAs, migrations
│   │   └── daos/
│   │       ├── profile_dao.dart             # SQLite queries for profiles & user_settings
│   │       ├── wallet_dao.dart              # SQLite queries & balance updates for wallets
│   │       ├── category_dao.dart            # SQLite queries for categories
│   │       ├── budget_dao.dart              # SQLite queries for monthly budgets
│   │       ├── transaction_dao.dart         # Indexed search/filter/analytics queries + atomic transfer TX
│   │       └── sync_queue_dao.dart          # Outbox FIFO CRUD, backoff scheduling, sync_metadata
│   └── remote/
│       ├── supabase_client_provider.dart    # Initializes Supabase with SecureStorage adapter
│       ├── auth_remote_api.dart             # GoTrue Auth calls (signUp, signIn, reset, refresh, signOut)
│       ├── profile_remote_api.dart          # PostgREST profile & user_settings endpoints
│       ├── wallet_remote_api.dart           # PostgREST wallet fetch/upsert + rpc_soft_delete_wallet
│       ├── transaction_remote_api.dart      # PostgREST delta pull + transaction/transfer RPCs
│       ├── budget_remote_api.dart           # PostgREST category & budget endpoints
│       └── sync_remote_api.dart             # rpc_sync_batch + export/delete Edge Functions
├── services/
│   ├── connectivity_service.dart            # Real internet reachability stream
│   ├── auth_service.dart                    # Online signup/bootstrap, offline session policy, safe logout
│   ├── seed_bootstrap_service.dart          # Default categories & optional sample data seeding
│   └── analytics_aggregation_service.dart   # Weekly/Monthly/Annual chart series computed from SQLite
├── sync/
│   ├── sync_engine.dart                     # Single-flight push/pull coordinator
│   ├── conflict_resolver.dart               # LWW metadata resolution & wallet balance reconciliation
│   └── backoff_policy.dart                  # Exponential backoff + jitter scheduler
├── repositories/
│   ├── auth_repository.dart                 # Bridges AuthService + per-user SQLite DB lifecycle
│   ├── profile_repository.dart              # Local-first Profile/Settings read/write + sync enqueue
│   ├── wallet_repository.dart               # Local-first Wallet CRUD + sync enqueue
│   ├── transaction_repository.dart          # Local-first Transaction/Transfer atomic CRUD + sync enqueue
│   ├── category_repository.dart             # Local-first Category CRUD + sync enqueue
│   └── budget_repository.dart               # Local-first Budget CRUD + live spent summary
├── controllers/
│   ├── app_scope.dart                       # Existing InheritedNotifier DI scope
│   ├── navigation_controller.dart           # Existing 10-route navigation state
│   ├── auth_controller.dart                 # Auth UI state, lock state, online-registration guard
│   ├── sync_controller.dart                 # Pending sync count & last sync state
│   └── finance_controller.dart              # Delegates to Repositories/Services while preserving UI contract
├── theme/                                   # Existing Material 3 light/dark theme tokens
├── views/                                   # Existing 10 UI views (preserved)
└── widgets/                                 # Existing sheets & cards (preserved)
```

### Layer Communication Rules
- `views/` & `widgets/` talk **only** to `controllers/`.
- `controllers/` talk **only** to `repositories/` & `services/` (never raw `Database` or `SupabaseClient`).
- `repositories/` coordinate `data_sources/local/daos/` + `sync/` (writes go to SQLite first, then signal `SyncEngine`).
- `data_sources/remote/` talks **only** to Supabase over TLS and never imports Flutter UI packages.

---

## 2. Defense-in-Depth Financial Security Design

> **Security Realism:** No software system is 100% immune to compromise—especially on a physically rooted/jailbroken device. These controls provide layered defense while documenting residual risks honestly.

### A. Authentication & Account Security
- Enforce strong passwords (`>= 8` chars, mixed classes) + Supabase email verification before first data initialization.
- Access JWTs (`1h`) + rotating refresh tokens stored **only** in `flutter_secure_storage` (Android Keystore / iOS Keychain).
- Rate limiting handled at Supabase Auth gateway; password reset uses generic responses to prevent email enumeration.

### B. Local Database Security (SQLCipher + Keystores)
- `CryptoKeyService` generates a 256-bit random key via `Random.secure()` stored in hardware-backed Keystore/Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- `sqflite_sqlcipher` encrypts `inout_<user_uuid>.db` at rest; `android:allowBackup="false"` prevents un-keyed cloud backups.
- **Residual Risk (Rooted/Jailbroken Devices):** A device attacker with `root`/Frida runtime hooking can read unlocked app memory. Optional runtime integrity checks can warn users or lock cached offline access when tampering is detected.

### C. PostgreSQL, API & Financial Integrity
- **Zero Admin Keys in App:** `SUPABASE_SERVICE_ROLE_KEY` never ships in Flutter; it lives solely in Supabase Edge Functions.
- **Strict RLS:** Enabled and forced on all 7 tables (`auth.uid() = user_id`), plus FK ownership checks on transactions/budgets.
- **TLS & Parameterization:** `HTTPS/TLS 1.2+` enforced (`usesCleartextTraffic="false"`). Zero string-concatenated SQL anywhere.
- **ACID & Idempotency:** All financial writes (`addTransaction`, `deleteTransaction`, `transferFunds`) run inside single local SQLite transactions and replay-safe PostgreSQL RPCs backed by `processed_mutations(client_mutation_id)`.

### D. Offline Access & Privacy Policy (RA 10173 — Philippine Data Privacy Act of 2012)
- **Data Minimization:** Only profile info (`full_name`, `email`) and user-entered wallet/ledger data are collected.
- **Account Isolation:** Per-user database files (`inout_<user_uuid>.db`) guarantee User B can never read User A's cached records.
- **User Rights:** `export-user-data` (portability) and `delete-user-account` (erasure) Edge Functions plus `LogSanitizer` (strips tokens/amounts in release logs).

---

## 3. Security Threat Modeling Matrix

| # | Threat | Impact | Attack Scenario | Mitigation | How to Test |
| :- | :--- | :--- | :--- | :--- | :--- |
| 1 | Unauthorized Account Access | Full financial exposure | Credential stuffing against login | Auth rate limits, strong passwords, email verification, Biometric/PIN lock | Burst 10 bad logins in Postman -> assert `429` |
| 2 | Token Theft | Session hijacking | Malware reads `SharedPreferences` | Keystore/Keychain via `flutter_secure_storage` + refresh rotation | Inspect app XML prefs/SQLite via `adb` -> assert 0 JWTs |
| 3 | SQL Injection | DB corruption / leak | `'; DROP TABLE ...` in search/notes | `?` parameter binding in SQLite & PostgREST/PLpgSQL RPCs | Submit SQLi payloads in search/notes -> verify literal storage |
| 4 | Broken Access Control | Cross-user data access | User B calls API with User A UUID | PostgreSQL RLS + FK ownership checks in RPCs | Test User B JWT on User A IDs in Postman -> assert `0 rows`/`403` |
| 5 | Insecure Local Storage | Cleartext ledger exposure | Reading unencrypted `.db` file | SQLCipher AES-256 + `allowBackup="false"` | Run `sqlite3` CLI on pulled `.db` -> assert encrypted error |
| 6 | Database Extraction | Offline brute force | Physical pull of DB file | High-entropy 256-bit CSPRNG key in Keystore/Keychain | Verify DB cannot open with PIN or empty key |
| 7 | API Abuse / Flooding | Service/DB degradation | Automated spam of sync/writes | Gateway rate limits, batch limit (`<= 50`), DB `CHECK` rules | Send `51`-item batch or `amount <= 0` -> assert `400` |
| 8 | Man-in-the-Middle (MitM) | Payload interception | Public Wi-Fi downgrade attack | TLS-only transport, cleartext blocked in OS manifests | Test HTTP endpoint -> confirm OS blocks connection |
| 9 | Cross-Account Leakage | Wrong user sees history | Offline logout + second user login | Separate `inout_<user_uuid>.db` per user | Login User A -> add wallet -> login User B -> assert isolated |
| 10 | Duplicate Transactions | Double balance deduction | Flaky mobile network retry | UUID PKs + `processed_mutations` idempotency check | Replay `rpc_transfer_funds` twice in Postman -> 1 transfer |
| 11 | Compromised/Rooted Device | Memory extraction | Frida hook while app unlocked | Integrity warning + Biometric/PIN re-lock; RLS bounds blast radius | Verify lock trigger and server-only multi-user isolation |
| 12 | Sync Payload Tampering | Forged wallet balances | Client sends fake `balance_centavos` | RPCs ignore client balance and compute deltas from `amount_centavos > 0` | Send negative amount in Postman -> assert `CHECK` rejection |

---

## 4. Pre-Production Security Checklist
- [ ] RLS enabled and verified on all 7 PostgreSQL tables.
- [ ] `SUPABASE_SERVICE_ROLE_KEY` absent from `flutter_app/` and Git history.
- [ ] `android:allowBackup="false"` and `usesCleartextTraffic="false"` configured.
- [ ] SQLCipher confirmed unreadable without Keystore/Keychain key.
- [ ] All financial RPCs enforce `client_mutation_id` idempotency & positive centavos.
- [ ] Release builds scrub sensitive logs via `LogSanitizer`.
