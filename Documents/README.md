# InOut — Backend Architecture & Development Documentation

**Application:** InOut — Personal Finance, Expense & Wallet Tracker (*"Where is my money?"*)  
**Platform:** Mobile Application (Flutter & Dart)  
**Architecture:** Offline-First MVC + Repository + Service Layers  
**Stack:** Flutter / Dart · SQLite (SQLCipher) · Supabase (Auth, PostgREST, PostgreSQL, RPCs, Edge Functions) · Postman

> **Status:** Planning & Architecture Blueprint (Pre-Implementation).  
> All specifications preserve the existing UI screens, navigation (`AppRoute`), and features in `flutter_app/lib/`.

---

## Documentation Index

| Document | Scope |
| :--- | :--- |
| [**1. Overview, Architecture & Auth Flow (This File)**](README.md) | Existing frontend audit, 7-layer architecture, package justifications, initial online registration & offline-first session flowcharts. |
| [**2. Database Architecture & ERD**](DATABASE_SCHEMA.md) | Integer minor-unit (`centavos`) money model, SQLCipher local schema, migrations, Supabase PostgreSQL schema, RLS policies, and Mermaid ERD. |
| [**3. Sync Engine & API Specification**](SYNC_AND_API.md) | Hybrid sync strategy, outbox queue, backoff retry, conflict resolution, 8 scenario walkthroughs, and Postman-ready REST/RPC/Edge API docs. |
| [**4. Folder Structure & Security Design**](ARCHITECTURE_AND_SECURITY.md) | Production `lib/` folder tree, per-file responsibilities, SQLCipher/Keystore/RLS defense-in-depth, RA 10173 privacy, and 12-threat assessment matrix. |
| [**5. Development Roadmap & Testing Strategy**](ROADMAP_AND_TESTING.md) | Step-by-step Phases 1–10 with checklists, dependencies, and comprehensive unit, database, Postman, sync, and security test scenarios. |

---

## 1. Existing Frontend Audit & Feature Mapping

The current `flutter_app/lib/` implementation uses `AppScope` (`InheritedNotifier`), `NavigationController` (10 `AppRoute` destinations), and `FinanceController` (`ChangeNotifier`). The backend integrates directly beneath `FinanceController` without altering UI behavior:

| Existing View / Sheet | Current State & Interactions | Backend Requirement |
| :--- | :--- | :--- |
| `SplashView` | 2.75s brand animation -> routes to Login | Check encrypted session & SQLite readiness during splash; route to `DashboardView` if session is valid offline/online, else `LoginView`. |
| `LoginView` | Sign In, Sign Up (`Full Name`, `Email`, `Password`), `Forgot password?` | Enforce internet connectivity for initial registration (`Supabase Auth signUp` + cloud profile + SQLite init), login, and `resetPasswordForEmail`. |
| `DashboardView` | Greeting, budget alert banner, `Total Balance` + `Hide/Show`, `Add Money` / `Add Expense` / `Transfer`, `My Wallets` carousel (`Cash` first), `Recent Transactions` | Serve reads from encrypted SQLite (`0ms` wait); persist `hideBalance`; dispatch background sync when online. |
| `WalletsView` & `AddWalletSheet` | Total across wallets, stacked wallet cards (`9` themes), preset/custom wallet creation | Query active wallets (`deleted_at IS NULL`); create wallet with UUIDv4 + `sync_queue` `UPSERT`. |
| `WalletDetailsView` | Wallet card, `Total Received`, `Total Spent`, `Wallet History` | Query wallet totals and `transactions WHERE wallet_id = ? AND deleted_at IS NULL`; support safe soft-delete. |
| `TransactionsView` & `TransactionDetailSheet` | Search (`title`/`notes`), filters (`wallet`, `category`, `type`), grouped by `date` desc, detail sheet, delete | Indexed SQLite search/filter queries; atomic soft-delete + wallet balance reversal in one SQLite `TRANSACTION`. |
| `AddTransactionView` | Expense/Income toggle, `₱` amount, description, category chips + inline `+ Add`, wallet selector, `YYYY-MM-DD` date, notes | Validate positive centavos; atomic SQLite insert + optional new category/budget + wallet balance update + outbox enqueue. |
| `TransferSheet` | `From` wallet, `To` wallet, amount, optional note | Atomic dual-entry SQLite transaction (`transfer_group_id`) updating both wallets; synced atomically via PostgreSQL `rpc_transfer_funds`. |
| `StatisticsView` | `Weekly` / `Monthly` / `Annual` tabs, bar charts, `Wallet Activity`, `Budget Comparison`, `Category Breakdown` | SQLite aggregations excluding `'Transfer'` from income/expense totals so internal transfers never inflate spending. |
| `BudgetView` | Monthly remaining budget, usage %, inline category limit edit (`min ₱500`), add/delete category, warning badges | SQLite `budgets` (`period_month = 'YYYY-MM'`) & `categories` CRUD + live monthly transaction totals. |
| `ProfileView` | Avatar/name/email, `Manage Wallets`, `Dark Mode`, `Account Settings`, `Security` (Biometric / 6-digit PIN), `Restore Default Sample Data`, `Logout` | Syncable preferences (`user_settings`), Keystore/Keychain-backed Biometric/PIN flags, safe logout, data export & account deletion. |

---

## 2. System Architecture & Architectural Layers

```mermaid
flowchart TB
    subgraph Device["Flutter Mobile Application (Android / iOS)"]
        direction TB
        L1["1. Presentation Layer<br/>Views &amp; Widgets (Existing UI Preserved)"]
        L2["2. Controller Layer<br/>AuthController · FinanceController · SyncController · NavigationController"]
        L3["3. Repository Layer<br/>Auth · Profile · Wallet · Transaction · Category · Budget Repositories"]
        L4["4. Service Layer<br/>AuthService · ConnectivityService · AnalyticsService · BiometricPinService"]

        subgraph L5["5. Data Source Layer"]
            LOCAL["Local Data Source<br/>SQLCipher Encrypted SQLite + DAOs"]
            SECURE["Platform Secure Storage<br/>Android Keystore / iOS Keychain"]
            REMOTE["Remote Data Source<br/>Supabase Client (Auth · PostgREST · RPC · Edge)"]
        end

        L6["6. Synchronization Layer<br/>SyncEngine · SyncQueueProcessor · ConflictResolver · BackoffPolicy"]
        L7["7. Core Layer<br/>EnvConfig · Money (Centavos) · UUID · Validators · AppExceptions · LogSanitizer"]

        L1 --> L2
        L2 --> L3
        L2 --> L4
        L3 --> LOCAL
        L3 --> L6
        L4 --> SECURE
        L4 --> REMOTE
        L6 --> LOCAL
        L6 --> REMOTE
        L1 -.-> L7
        L3 -.-> L7
        L6 -.-> L7
    end

    subgraph Cloud["Supabase Cloud Backend (HTTPS / TLS 1.3)"]
        AUTH["Supabase Authentication<br/>GoTrue JWT + Refresh Token Rotation"]
        REST["PostgREST API<br/>/rest/v1/* (RLS Protected)"]
        RPC["PostgreSQL RPC Functions<br/>Atomic Financial &amp; Batch Sync Writes"]
        EDGE["Supabase Edge Functions<br/>export-user-data · delete-user-account"]
        PG[("PostgreSQL Database<br/>UUID PKs · BIGINT Centavos · RLS")]

        AUTH --> PG
        REST --> PG
        RPC --> PG
        EDGE --> AUTH
        EDGE --> PG
    end

    REMOTE <-->|"TLS 1.3 + Bearer JWT + apikey"| AUTH
    REMOTE <-->|"Single-Record Reads &amp; Prefs"| REST
    REMOTE <-->|"Atomic Multi-Row Writes"| RPC
    REMOTE <-->|"Privileged Account Ops"| EDGE
```

### Dependency Justification

| Package | Responsibility | Why It Is Needed |
| :--- | :--- | :--- |
| `supabase_flutter` | Supabase Auth, PostgREST, RPC, and Edge Functions client | Manages JWT session refresh, parameterized queries, and RPC invocations without duplicating auth/HTTP plumbing. |
| `sqflite_sqlcipher` | AES-256 encrypted local SQLite engine | Protects local financial balances, merchant names, and account masks at rest against casual DB extraction. |
| `flutter_secure_storage` | Android Keystore & iOS Keychain wrapper | Stores the 256-bit SQLCipher encryption key, Supabase session tokens, and salted PIN hash outside plain SQLite/prefs. |
| `uuid` | RFC 4122 UUIDv4 generator | Generates globally unique primary keys and `client_mutation_id` idempotency keys offline. |
| `connectivity_plus` + `internet_connection_checker_plus` | Network state + true internet reachability | Prevents false "online" triggers on captive Wi-Fi before registration or background sync. |
| `local_auth` | OS Biometric authentication | Enforces the `ProfileView` Biometric unlock toggle offline and online. |
| `crypto` | SHA-256 / PBKDF2 hashing | Hashes the optional 6-digit PIN with a per-user random salt before Secure Storage persistence. |

---

## 3. Authentication & Offline-First Workflow

### A. Initial Access & Online Registration Flowchart

First-time account registration **must** occur while online.

```mermaid
flowchart TD
    A([App Launch — SplashView]) --> B{"Cached valid session<br/>in Secure Storage?"}
    B -- Yes --> C([Check Lock &amp; Load Encrypted SQLite])
    B -- No --> D{"Internet &amp; Supabase<br/>reachable?"}
    D -- No --> E["LoginView: Show 'Internet connection required<br/>for first-time registration or sign-in'"]
    E --> D
    D -- Yes --> F["User submits Sign Up (Name, Email, Password)"]
    F --> G["Supabase Auth signUp()"]
    G -- Error / Unverified --> H["Display safe validation or verification notice"]
    G -- Success JWT + user_id --> I["PG Trigger creates profiles, user_settings &amp; default categories"]
    I --> J["Generate 256-bit SQLCipher key -> Store in Keystore/Keychain"]
    J --> K["Create encrypted inout_&lt;user_uuid&gt;.db + Run v1 Migrations"]
    K --> L["Download initial cloud data into SQLite + set last_synced_at"]
    L --> M([Navigate to DashboardView — Offline Ready])
```

### B. Subsequent Access & Offline-First Data Flowchart

```mermaid
flowchart TD
    S([App Launch — Subsequent Open]) --> T["Read session + last_user_id from Secure Storage"]
    T --> U{"Session present?"}
    U -- No --> Login([LoginView])
    U -- Yes --> Lock{"Biometric or PIN<br/>lock enabled?"}
    Lock -- Yes --> Verify["Verify Biometric / PIN offline"]
    Verify -- Fail --> Lock
    Verify -- Pass --> OpenDB
    Lock -- No --> OpenDB

    OpenDB["Unlock inout_&lt;user_uuid&gt;.db with Keystore/Keychain key"] --> Load["Load Dashboard / Wallets / Transactions / Budgets from SQLite"]
    Load --> ShowUI([Render DashboardView immediately])
    ShowUI --> Net{"Device Online?"}
    Net -- No --> Offline["Full Offline CRUD<br/>All changes recorded in SQLite + sync_queue"]
    Net -- Yes --> Refresh{"JWT valid or<br/>Refresh succeeds?"}
    Refresh -- "401 Revoked" --> Reauth["Clear JWT tokens · Preserve encrypted local DB<br/>Prompt re-login for same user_id to resume sync"]
    Refresh -- Valid --> Sync["Run SyncEngine: Push FIFO sync_queue -> Pull delta"]
    Sync --> RefreshUI([Notify FinanceController -> Seamless UI Update])
```

### C. Handling Expired or Revoked Sessions Offline

1. **Access JWT Expired While Offline (Expected):** Access tokens expire after ~1 hour (`3600s`). Because the device holds the user's cryptographic session and Keystore-backed DB key (optionally behind Biometric/PIN), **offline reads and writes continue uninterrupted**. When connectivity returns, `SyncEngine` refreshes the JWT via `refreshSession()` before syncing.
2. **Offline Grace Window (`14 Days`):** Store `last_online_verified_at` in Secure Storage. If a device stays offline longer than 14 days, require online re-authentication before modifying settings or syncing.
3. **Revoked Session on Reconnect (`invalid_grant` / password changed elsewhere):** Immediately halt `SyncEngine`, delete JWTs from Secure Storage, and route to `LoginView`. **Never delete `inout_<user_uuid>.db` while unsynced `sync_queue` entries exist**—once the **same `user_id`** re-authenticates online, unlock that encrypted DB and flush the queue. If a **different** `user_id` signs in, open a separate `inout_<new_user_uuid>.db`.
4. **No Plain-Text Passwords:** Passwords exist transiently in form controllers during authentication and are never persisted to SQLite or Secure Storage.
