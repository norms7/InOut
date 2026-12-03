import 'package:flutter/foundation.dart';

import '../data/seed_data.dart';
import '../models/budget_category_model.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';

class FinanceController extends ChangeNotifier {
  bool _isAuthenticated = false;
  bool _hideBalance = false;
  UserProfileModel _user = SeedData.initialUser;
  UserSettingsModel _settings = SeedData.initialSettings;
  List<WalletModel> _wallets = List.of(SeedData.initialWallets);
  List<TransactionModel> _transactions = List.of(SeedData.initialTransactions);
  List<BudgetCategoryModel> _budgetCategories = List.of(
    SeedData.initialBudgetCategories,
  );

  bool get isAuthenticated => _isAuthenticated;
  bool get hideBalance => _hideBalance;
  UserProfileModel get user => _user;
  UserSettingsModel get settings => _settings;
  List<WalletModel> get wallets => List.unmodifiable(_wallets);
  List<TransactionModel> get transactions => List.unmodifiable(_transactions);
  List<BudgetCategoryModel> get budgetCategories =>
      List.unmodifiable(_budgetCategories);

  double get totalBalance =>
      _wallets.fold(0, (sum, wallet) => sum + wallet.balance);

  Map<String, double> get categorySpentMap {
    final seedIdsRemaining = _transactions
        .where((t) => t.isSeed)
        .map((t) => t.id)
        .toSet();
    final activeCategories = _budgetCategories.map((b) => b.category).toSet();

    final map = <String, double>{
      for (final bc in _budgetCategories) bc.category: bc.baselineSpent,
    };

    for (final seed in SeedData.initialTransactions) {
      if (seed.type == TransactionType.expense &&
          !seedIdsRemaining.contains(seed.id)) {
        final fallback = _budgetCategories.isNotEmpty
            ? _budgetCategories.first.category
            : 'Others';
        final cat =
            activeCategories.contains(seed.category) ? seed.category : fallback;
        if (map.containsKey(cat)) {
          map[cat] = (map[cat]! - seed.amount).clamp(0, double.infinity);
        }
      }
    }

    for (final tx in _transactions) {
      if (!tx.isSeed &&
          tx.type == TransactionType.expense &&
          tx.category != 'Transfer' &&
          tx.date.startsWith('2026-12')) {
        final cat = activeCategories.contains(tx.category)
            ? tx.category
            : (activeCategories.contains('Others')
                ? 'Others'
                : (_budgetCategories.isNotEmpty
                    ? _budgetCategories.first.category
                    : null));
        if (cat != null && map.containsKey(cat)) {
          map[cat] = map[cat]! + tx.amount;
        }
      }
    }

    return map;
  }

  double get totalBudgetLimit =>
      _budgetCategories.fold(0, (sum, item) => sum + item.limit);

  double get totalBudgetSpent =>
      categorySpentMap.values.fold(0, (sum, value) => sum + value);

  double get remainingBudget => totalBudgetLimit - totalBudgetSpent;

  int get budgetUsagePercent {
    if (totalBudgetLimit <= 0) return 0;
    return ((totalBudgetSpent / totalBudgetLimit) * 100).round();
  }

  double get userAddedIncome {
    return _transactions
        .where((t) => !t.isSeed && t.type == TransactionType.income && t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amount);
  }

  double get userAddedExpense {
    return _transactions
        .where((t) => !t.isSeed && t.type == TransactionType.expense && t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amount);
  }

  void toggleHideBalance() {
    _hideBalance = !_hideBalance;
    notifyListeners();
  }

  void login(String email, {String? name}) {
    final cleanEmail =
        email.trim().isEmpty ? SeedData.initialUser.email : email.trim();
    final resolvedName = (name != null && name.trim().isNotEmpty)
        ? name.trim()
        : (cleanEmail.toLowerCase() == SeedData.initialUser.email
            ? SeedData.initialUser.name
            : _nameFromEmail(cleanEmail));

    _user = UserProfileModel(
      name: resolvedName,
      email: cleanEmail,
      initials: _computeInitials(resolvedName),
    );
    _isAuthenticated = true;
    notifyListeners();
  }

  void logout() {
    _isAuthenticated = false;
    notifyListeners();
  }

  TransactionModel addTransaction({
    required String title,
    required double amount,
    required TransactionType type,
    required String category,
    required String walletId,
    required String date,
    String? notes,
  }) {
    final now = DateTime.now();
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final minute = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    final cleanAmount = amount.abs();

    final tx = TransactionModel(
      id: 'tx-${now.microsecondsSinceEpoch}',
      title: title.trim(),
      amount: cleanAmount,
      type: type,
      category: category,
      walletId: walletId,
      date: date,
      timeLabel: '$hour12:$minute $period',
      notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      isSeed: false,
    );

    _wallets = _wallets.map((w) {
      if (w.id != walletId) return w;
      if (type == TransactionType.income) {
        return w.copyWith(
          balance: w.balance + cleanAmount,
          totalReceived: w.totalReceived + cleanAmount,
        );
      }
      return w.copyWith(
        balance: (w.balance - cleanAmount).clamp(0, double.infinity),
        totalSpent: w.totalSpent + cleanAmount,
      );
    }).toList();

    _transactions = [tx, ..._transactions]
      ..sort((a, b) => b.date.compareTo(a.date));

    notifyListeners();
    return tx;
  }

  void deleteTransaction(String id) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final target = _transactions[index];

    _wallets = _wallets.map((w) {
      if (w.id != target.walletId) return w;
      if (target.type == TransactionType.income) {
        return w.copyWith(
          balance: (w.balance - target.amount).clamp(0, double.infinity),
          totalReceived:
              (w.totalReceived - target.amount).clamp(0, double.infinity),
        );
      }
      return w.copyWith(
        balance: w.balance + target.amount,
        totalSpent: (w.totalSpent - target.amount).clamp(0, double.infinity),
      );
    }).toList();

    _transactions = _transactions.where((t) => t.id != id).toList();
    notifyListeners();
  }

  bool transferFunds({
    required String fromId,
    required String toId,
    required double amount,
    String? note,
  }) {
    if (fromId == toId || amount <= 0) return false;
    final source = _wallets
        .cast<WalletModel?>()
        .firstWhere((w) => w?.id == fromId, orElse: () => null);
    final dest = _wallets
        .cast<WalletModel?>()
        .firstWhere((w) => w?.id == toId, orElse: () => null);
    if (source == null || dest == null || source.balance < amount) {
      return false;
    }

    final now = DateTime.now();
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final minute = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    final timeLabel = '$hour12:$minute $period';
    const today = '2026-12-03';

    final outTx = TransactionModel(
      id: 'tx-out-${now.microsecondsSinceEpoch}',
      title: 'Transfer to ${dest.shortName}',
      amount: amount,
      type: TransactionType.expense,
      category: 'Transfer',
      walletId: fromId,
      date: today,
      timeLabel: timeLabel,
      notes: (note?.trim().isNotEmpty ?? false)
          ? note!.trim()
          : 'Moved from ${source.name} to ${dest.name}',
    );

    final inTx = TransactionModel(
      id: 'tx-in-${now.microsecondsSinceEpoch + 1}',
      title: 'Transfer from ${source.shortName}',
      amount: amount,
      type: TransactionType.income,
      category: 'Transfer',
      walletId: toId,
      date: today,
      timeLabel: timeLabel,
      notes: (note?.trim().isNotEmpty ?? false)
          ? note!.trim()
          : 'Received from ${source.name}',
    );

    _wallets = _wallets.map((w) {
      if (w.id == fromId) {
        return w.copyWith(
          balance: w.balance - amount,
          totalSpent: w.totalSpent + amount,
        );
      }
      if (w.id == toId) {
        return w.copyWith(
          balance: w.balance + amount,
          totalReceived: w.totalReceived + amount,
        );
      }
      return w;
    }).toList();

    _transactions = [inTx, outTx, ..._transactions];
    notifyListeners();
    return true;
  }

  WalletModel addWallet({
    required String name,
    required String shortName,
    required String accountMask,
    required String typeLabel,
    required String compactTypeLabel,
    required double balance,
    required WalletTheme theme,
  }) {
    final safeBalance = balance.clamp(0, double.infinity).toDouble();
    final wallet = WalletModel(
      id: 'wallet-${DateTime.now().microsecondsSinceEpoch}',
      name: name.trim(),
      shortName: shortName.trim().isEmpty ? name.trim() : shortName.trim(),
      accountMask: accountMask.trim().isEmpty ? '•••• 0000' : accountMask.trim(),
      typeLabel: typeLabel,
      compactTypeLabel: compactTypeLabel,
      balance: safeBalance,
      totalReceived: safeBalance,
      totalSpent: 0,
      theme: theme,
    );

    _wallets = _putCashFirst([..._wallets, wallet]);
    notifyListeners();
    return wallet;
  }

  static List<WalletModel> _putCashFirst(List<WalletModel> wallets) {
    final cash = wallets.where(
      (w) => w.id == 'cash' || w.theme == WalletTheme.cash,
    );
    final others = wallets.where(
      (w) => w.id != 'cash' && w.theme != WalletTheme.cash,
    );
    return [...cash, ...others];
  }

  void updateBudgetLimit(String category, double limit) {
    final safeLimit = limit < 500 ? 500.0 : limit;
    _budgetCategories = _budgetCategories
        .map((b) => b.category == category ? b.copyWith(limit: safeLimit) : b)
        .toList();
    notifyListeners();
  }

  bool addExpenseCategory(String category, {double limit = 3000}) {
    final trimmed = category.trim();
    if (trimmed.isEmpty) return false;
    final exists = _budgetCategories
        .any((b) => b.category.toLowerCase() == trimmed.toLowerCase());
    if (exists) return false;

    _budgetCategories = [
      ..._budgetCategories,
      BudgetCategoryModel(
        category: trimmed,
        baselineSpent: 0,
        limit: limit < 500 ? 500 : limit,
      ),
    ];
    notifyListeners();
    return true;
  }

  void deleteExpenseCategory(String category) {
    if (_budgetCategories.length <= 1) return;
    _budgetCategories =
        _budgetCategories.where((b) => b.category != category).toList();
    notifyListeners();
  }

  void updateUser({String? name, String? email}) {
    final nextName = name ?? _user.name;
    _user = _user.copyWith(
      name: nextName,
      email: email ?? _user.email,
      initials: _computeInitials(nextName),
    );
    notifyListeners();
  }

  void updateSettings({
    String? currency,
    bool? notificationsEnabled,
    bool? biometricEnabled,
    bool? pinEnabled,
    bool? darkMode,
  }) {
    _settings = _settings.copyWith(
      currency: currency,
      notificationsEnabled: notificationsEnabled,
      biometricEnabled: biometricEnabled,
      pinEnabled: pinEnabled,
      darkMode: darkMode,
    );
    notifyListeners();
  }

  void resetDemoData() {
    _user = SeedData.initialUser;
    _settings = SeedData.initialSettings;
    _wallets = List.of(SeedData.initialWallets);
    _transactions = List.of(SeedData.initialTransactions);
    _budgetCategories = List.of(SeedData.initialBudgetCategories);
    _hideBalance = false;
    notifyListeners();
  }

  static String _computeInitials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
    }
    if (name.trim().length >= 2) {
      return name.trim().substring(0, 2).toUpperCase();
    }
    return 'MR';
  }

  static String _nameFromEmail(String email) {
    final local = email.split('@').first;
    return local
        .replaceAll(RegExp(r'[._-]+'), ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }
}
