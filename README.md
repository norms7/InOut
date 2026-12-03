# InOut — Where is my money?

A Philippine Peso (`₱`) personal finance, multi-wallet, and monthly budget tracker designed for tracking **Cash on-hand**, **GCash**, **maya**, **BDO**, **BPI**, and custom bank or e-wallet accounts with clean **Flutter MVC** architecture and a synchronized web preview.

---

## Features

- **Multi-Wallet Management (Cash First)**: Keeps your physical **Cash** wallet ordered first in both the horizontal **My Wallets** carousel and the **Wallets** list, alongside GCash, maya, BDO, BPI, UnionBank, SeaBank, GoTyme, and custom wallets.
- **Total Balance & Quick Actions**: Hide/show balances (`₱••,•••.••`), log **Add Money** or **Add Expense**, and perform instant **Wallet-to-Wallet Transfers** with automatic dual-entry transaction logging.
- **Transactions & Filtering**: Search by merchant or note and filter by wallet, category, or transaction type, with swipe/sheet details and direct transaction deletion.
- **Monthly Budget & Custom Categories**: Track category spend against monthly limits with **Near Limit** and **Over Budget** alerts, inline limit editing, and custom expense category add/delete.
- **Interactive Analytics (Statistics)**: Switch across **Weekly**, **Monthly**, and **Annual** views with interactive bar charts, budget comparison progress, and per-wallet spending activity.
- **Profile, Security & Dark Mode**: Toggle **Dark Mode**, edit display name and email, manage biometric/PIN preferences, or restore default sample data.
- **Floating Rounded 5-Tab Navbar**: Smooth animated navigation across **Home**, **Wallets**, **Transactions**, **Statistics**, and **Budget**.

---

## Module Screenshots

### 1. Authentication & Onboarding

| Splash Screen | Login / Sign Up |
| :---: | :---: |
| <img src="docs/screenshots/01-splash.png" alt="Splash Screen" width="260" /> | <img src="docs/screenshots/02-login.png" alt="Login and Sign Up" width="260" /> |

- **Splash (`splash_view.dart`)**: Branded entry screen with animated logo entrance and **Get Started** CTA.
- **Login / Sign Up (`login_view.dart`)**: Mode switcher between sign-in and account registration, password visibility toggle, and reset notice.

---

### 2. Core Dashboard & Wallet Management

| Dashboard | My Wallets | Wallet Details |
| :---: | :---: | :---: |
| <img src="docs/screenshots/03-dashboard.png" alt="Dashboard Module" width="240" /> | <img src="docs/screenshots/04-wallets.png" alt="My Wallets Module" width="240" /> | <img src="docs/screenshots/05-wallet-details.png" alt="Wallet Details Module" width="240" /> |

- **Dashboard (`dashboard_view.dart`)**: Total Balance summary card, quick actions (**Add Money**, **Add Expense**, **Transfer**), slidable **My Wallets** carousel (Cash card first), budget alert banner, and **Recent Transactions**.
- **Wallets (`wallets_view.dart`)**: Full stacked wallet cards with total balance overview and **Add Wallet** modal (`add_wallet_sheet.dart`) featuring UnionBank, SeaBank, GoTyme, and Custom presets.
- **Wallet Details (`wallet_details_view.dart`)**: Wallet-specific card, **Total Received** vs. **Total Spent** metrics, and filtered transaction history.

---

### 3. Transactions & Expense Entry

| Transactions | Add Transaction |
| :---: | :---: |
| <img src="docs/screenshots/06-transactions.png" alt="Transactions Module" width="260" /> | <img src="docs/screenshots/09-add-transaction.png" alt="Add Transaction Module" width="260" /> |

- **Transactions (`transactions_view.dart`)**: Grouped chronological ledger with search bar, wallet/category/type filters, detail sheet (`transaction_detail_sheet.dart`), and one-tap deletion.
- **Add Transaction (`add_transaction_view.dart`)**: Segmented **Expense / Income** switch, large peso amount field, selectable category chips with inline **+ Add** custom category creation, wallet selector, date, and optional notes.

---

### 4. Analytics & Monthly Budgeting

| Statistics | Monthly Budget |
| :---: | :---: |
| <img src="docs/screenshots/07-statistics.png" alt="Statistics Module" width="260" /> | <img src="docs/screenshots/08-budget.png" alt="Monthly Budget Module" width="260" /> |

- **Statistics (`statistics_view.dart`)**: **Weekly**, **Monthly**, and **Annual** segmented analytics, interactive bar chart selection, category breakdown percentages, and **Wallet Activity** links.
- **Budget (`budget_view.dart`)**: Remaining monthly budget card with usage badge, inline limit editing, **Add Category** form, category deletion, and dynamic progress indicators.

---

### 5. Profile & Dark Mode

| Profile (Light Mode) | Profile (Dark Mode) |
| :---: | :---: |
| <img src="docs/screenshots/10-profile.png" alt="Profile Module Light Mode" width="260" /> | <img src="docs/screenshots/11-dark-mode.png" alt="Profile Module Dark Mode" width="260" /> |

- **Profile (`profile_view.dart`)**: User summary card, **Manage Wallets** shortcut, persisted **Dark Mode** switch, expandable **Account Settings**, **Security** (biometric & 6-digit PIN toggles), **Help and Support**, sample data reset, and **Logout**.

---

## Flutter MVC Project Structure (`flutter_app/`)

```text
flutter_app/
├── pubspec.yaml
├── analysis_options.yaml
├── test/
│   └── widget_test.dart                 # InOutApp navigation smoke test
└── lib/
    ├── main.dart                        # App entry point, ThemeMode & router
    ├── theme/
    │   └── app_theme.dart               # Light & Dark color tokens + Material 3 themes
    ├── utils/
    │   └── formatters.dart              # PHP (₱) currency & date formatters
    ├── data/
    │   └── seed_data.dart               # Initial wallets, transactions, budgets & charts
    ├── models/
    │   ├── budget_category_model.dart
    │   ├── transaction_model.dart
    │   ├── user_model.dart
    │   └── wallet_model.dart
    ├── controllers/
    │   ├── app_scope.dart               # InheritedNotifier dependency scope
    │   ├── finance_controller.dart      # Wallets, transactions, budgets & settings state
    │   └── navigation_controller.dart   # Route & bottom tab navigation state
    ├── views/
    │   ├── main_shell_view.dart         # Floating rounded 5-tab navigation shell
    │   ├── splash_view.dart
    │   ├── login_view.dart
    │   ├── dashboard_view.dart
    │   ├── wallets_view.dart
    │   ├── wallet_details_view.dart
    │   ├── add_transaction_view.dart
    │   ├── transactions_view.dart
    │   ├── budget_view.dart
    │   ├── statistics_view.dart
    │   └── profile_view.dart
    └── widgets/
        ├── add_wallet_sheet.dart
        ├── brand_mark.dart
        ├── category_icon.dart
        ├── transaction_detail_sheet.dart
        ├── transaction_row.dart
        ├── transfer_sheet.dart
        └── wallet_card.dart
```

---

## Running Locally

### Flutter App (`flutter_app/`)

> Requires **Flutter SDK 3.x** (`Dart >= 3.3.0`).

```bash
cd flutter_app
flutter pub get
flutter run
```

To run the Flutter widget smoke test:

```bash
cd flutter_app
flutter test
```

---

<div align="center">

**InOut** — *Where is my money?*
Built with Flutter & Dart MVC • `v1.0`

</div>
