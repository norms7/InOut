import '../models/budget_category_model.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';

class ChartBarPoint {
  final String shortLabel;
  final String fullLabel;
  final double amount;
  final double fraction;
  final bool highlight;
  final bool activeText;

  const ChartBarPoint({
    required this.shortLabel,
    required this.fullLabel,
    required this.amount,
    required this.fraction,
    this.highlight = false,
    this.activeText = false,
  });
}

class SeedData {
  SeedData._();

  static const UserProfileModel initialUser = UserProfileModel(
    name: 'Marco Reyes',
    email: 'marco@inout.ph',
    initials: 'MR',
  );

  static const UserSettingsModel initialSettings = UserSettingsModel(
    currency: 'PHP (₱)',
    notificationsEnabled: true,
    biometricEnabled: true,
    pinEnabled: true,
    darkMode: false,
  );

  static const List<WalletModel> initialWallets = [
    WalletModel(
      id: 'cash',
      name: 'Cash Wallet',
      shortName: 'Cash',
      accountMask: 'Physical PHP',
      typeLabel: 'On Hand',
      compactTypeLabel: 'Physical',
      balance: 4500,
      totalReceived: 8000,
      totalSpent: 3500,
      theme: WalletTheme.cash,
    ),
    WalletModel(
      id: 'gcash',
      name: 'GCash',
      shortName: 'GCash',
      accountMask: '•••• 3914',
      typeLabel: 'Digital Wallet',
      compactTypeLabel: 'E-Wallet',
      balance: 14820,
      totalReceived: 22500,
      totalSpent: 7680,
      theme: WalletTheme.gcash,
    ),
    WalletModel(
      id: 'maya',
      name: 'maya',
      shortName: 'maya',
      accountMask: '•••• 7820',
      typeLabel: 'Digital Wallet',
      compactTypeLabel: 'E-Wallet',
      balance: 9430,
      totalReceived: 14000,
      totalSpent: 4570,
      theme: WalletTheme.maya,
    ),
    WalletModel(
      id: 'bdo',
      name: 'BDO Unibank',
      shortName: 'BDO',
      accountMask: '•••• 4821',
      typeLabel: 'ATM / Debit',
      compactTypeLabel: 'Debit',
      balance: 24500,
      totalReceived: 35000,
      totalSpent: 10500,
      theme: WalletTheme.bdo,
    ),
    WalletModel(
      id: 'bpi',
      name: 'BPI Savings',
      shortName: 'BPI',
      accountMask: '•••• 9105',
      typeLabel: 'ATM / Debit',
      compactTypeLabel: 'Debit',
      balance: 15200,
      totalReceived: 28500,
      totalSpent: 13300,
      theme: WalletTheme.bpi,
    ),
  ];

  static const List<TransactionModel> initialTransactions = [
    TransactionModel(
      id: 'tx-1',
      title: 'Jollibee Bonifacio',
      amount: 245,
      type: TransactionType.expense,
      category: 'Food',
      walletId: 'gcash',
      date: '2026-12-03',
      timeLabel: '12:40 PM',
      notes: 'Lunch combo with colleagues',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-2',
      title: 'MRT Ayala Fare',
      amount: 28,
      type: TransactionType.expense,
      category: 'Transportation',
      walletId: 'cash',
      date: '2026-12-03',
      timeLabel: '8:15 AM',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-3',
      title: 'Freelance Retainer',
      amount: 18500,
      type: TransactionType.income,
      category: 'Income',
      walletId: 'bpi',
      date: '2026-12-02',
      timeLabel: '4:30 PM',
      notes: 'December design retainer',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-4',
      title: 'GrabCar to Ayala',
      amount: 310,
      type: TransactionType.expense,
      category: 'Transportation',
      walletId: 'maya',
      date: '2026-12-02',
      timeLabel: '9:10 AM',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-5',
      title: 'SM Supermarket',
      amount: 2480,
      type: TransactionType.expense,
      category: 'Grocery',
      walletId: 'bdo',
      date: '2026-12-01',
      timeLabel: '6:20 PM',
      notes: 'Weekly pantry restock',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-6',
      title: 'Shopee Checkout',
      amount: 1290,
      type: TransactionType.expense,
      category: 'Shopping',
      walletId: 'gcash',
      date: '2026-12-01',
      timeLabel: '11:05 AM',
      isSeed: true,
    ),
    TransactionModel(
      id: 'tx-7',
      title: 'Cash-In from BPI',
      amount: 10000,
      type: TransactionType.income,
      category: 'Transfer',
      walletId: 'gcash',
      date: '2026-11-28',
      timeLabel: '2:15 PM',
      isSeed: true,
    ),
  ];

  static const List<BudgetCategoryModel> initialBudgetCategories = [
    BudgetCategoryModel(category: 'Food', baselineSpent: 6800, limit: 7500),
    BudgetCategoryModel(category: 'Grocery', baselineSpent: 4950, limit: 7000),
    BudgetCategoryModel(category: 'Shopping', baselineSpent: 4400, limit: 4000),
    BudgetCategoryModel(
      category: 'Transportation',
      baselineSpent: 1650,
      limit: 4000,
    ),
    BudgetCategoryModel(category: 'Others', baselineSpent: 850, limit: 2500),
  ];

  static const double baselineWeeklyIncome = 18500;
  static const double baselineWeeklyExpenses = 4353;
  static const double baselineMonthlyIncome = 52000;
  static const double baselineAnnualIncome = 624000;
  static const double baselineAnnualExpenses = 284500;

  static const List<ChartBarPoint> weeklyBars = [
    ChartBarPoint(shortLabel: 'F', fullLabel: 'Nov 27', amount: 420, fraction: 0.35),
    ChartBarPoint(shortLabel: 'S', fullLabel: 'Nov 28', amount: 660, fraction: 0.55),
    ChartBarPoint(shortLabel: 'S', fullLabel: 'Nov 29', amount: 1020, fraction: 0.85, highlight: true),
    ChartBarPoint(shortLabel: 'M', fullLabel: 'Nov 30', amount: 540, fraction: 0.45),
    ChartBarPoint(shortLabel: 'T', fullLabel: 'Dec 1', amount: 360, fraction: 0.30),
    ChartBarPoint(shortLabel: 'W', fullLabel: 'Dec 2', amount: 310, fraction: 0.25),
    ChartBarPoint(shortLabel: 'T', fullLabel: 'Dec 3', amount: 1043, fraction: 0.60, highlight: true, activeText: true),
  ];

  static const List<ChartBarPoint> annualBars = [
    ChartBarPoint(shortLabel: 'Jul', fullLabel: 'Jul', amount: 22400, fraction: 0.60),
    ChartBarPoint(shortLabel: 'Aug', fullLabel: 'Aug', amount: 28100, fraction: 0.75),
    ChartBarPoint(shortLabel: 'Sep', fullLabel: 'Sep', amount: 20500, fraction: 0.55),
    ChartBarPoint(shortLabel: 'Oct', fullLabel: 'Oct', amount: 30800, fraction: 0.82),
    ChartBarPoint(shortLabel: 'Nov', fullLabel: 'Nov', amount: 34500, fraction: 0.92, highlight: true),
    ChartBarPoint(shortLabel: 'Dec', fullLabel: 'Dec', amount: 18650, fraction: 0.68, highlight: true, activeText: true),
  ];
}
