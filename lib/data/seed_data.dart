import '../models/budget_category_model.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';

class ChartBarPoint {
  final String shortLabel;
  final String fullLabel;
  final int amountCentavos;
  final double fraction;
  final bool highlight;
  final bool activeText;

  const ChartBarPoint({
    required this.shortLabel,
    required this.fullLabel,
    required this.amountCentavos,
    required this.fraction,
    this.highlight = false,
    this.activeText = false,
  });
}

/// Intentionally empty: new accounts start with no demo data.
class SeedData {
  SeedData._();

  static const UserProfileModel initialUser = UserProfileModel(
    name: 'User',
    email: '',
    initials: 'U',
  );

  static const UserSettingsModel initialSettings = UserSettingsModel(
    currency: 'PHP (₱)',
    notificationsEnabled: true,
    biometricEnabled: true,
    pinEnabled: true,
    darkMode: false,
  );

  static const List<WalletModel> initialWallets = [];
  static const List<TransactionModel> initialTransactions = [];
  static const List<BudgetCategoryModel> initialBudgetCategories = [];

  static const int baselineWeeklyIncomeCentavos = 0;
  static const int baselineWeeklyExpensesCentavos = 0;
  static const int baselineMonthlyIncomeCentavos = 0;
  static const int baselineAnnualIncomeCentavos = 0;
  static const int baselineAnnualExpensesCentavos = 0;

  // Kept as empty-valued bars: statistics_view indexes into these lists.
  static const List<ChartBarPoint> weeklyBars = [
    ChartBarPoint(shortLabel: 'F', fullLabel: 'Nov 27', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'S', fullLabel: 'Nov 28', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'S', fullLabel: 'Nov 29', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'M', fullLabel: 'Nov 30', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'T', fullLabel: 'Dec 1', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'W', fullLabel: 'Dec 2', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'T', fullLabel: 'Dec 3', amountCentavos: 0, fraction: 0, highlight: true, activeText: true),
  ];

  static const List<ChartBarPoint> annualBars = [
    ChartBarPoint(shortLabel: 'Jul', fullLabel: 'Jul', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'Aug', fullLabel: 'Aug', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'Sep', fullLabel: 'Sep', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'Oct', fullLabel: 'Oct', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'Nov', fullLabel: 'Nov', amountCentavos: 0, fraction: 0),
    ChartBarPoint(shortLabel: 'Dec', fullLabel: 'Dec', amountCentavos: 0, fraction: 0, highlight: true, activeText: true),
  ];
}