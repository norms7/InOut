import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/money/money.dart';
import '../core/security/biometric_pin_service.dart';
import '../core/security/secure_storage_service.dart';
import '../core/utils/uuid_generator.dart';
import '../data/seed_data.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/budget_category_model.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';
import '../repositories/budget_repository.dart';
import '../repositories/profile_repository.dart';
import '../repositories/transaction_repository.dart';
import '../repositories/wallet_repository.dart';
import '../services/analytics_aggregation_service.dart';
import '../services/seed_bootstrap_service.dart';

class FinanceController extends ChangeNotifier {
  final LocalDatabaseManager? _dbManager;
  final ProfileRepository? _profileRepo;
  final WalletRepository? _walletRepo;
  final BudgetRepository? _budgetRepo;
  final TransactionRepository? _txRepo;
  final SeedBootstrapService? _seedBootstrapService;
  final BiometricPinService? _biometricPinService;
  final SecureStorageService? _secureStorage;
  final AnalyticsAggregationService _analytics;
  final Future<void> Function()? _onPersistedMutation;

  String? _activeUserId;
  Future<void> _writeQueue = Future.value();

  bool _isAuthenticated = false;
  bool _hideBalance = false;
  UserProfileModel _user = SeedData.initialUser;
  UserSettingsModel _settings = SeedData.initialSettings;
  List<WalletModel> _wallets = List.of(SeedData.initialWallets);
  List<TransactionModel> _transactions = List.of(SeedData.initialTransactions);
  List<BudgetCategoryModel> _budgetCategories = List.of(
    SeedData.initialBudgetCategories,
  );

  FinanceController({
    LocalDatabaseManager? dbManager,
    ProfileRepository? profileRepo,
    WalletRepository? walletRepo,
    BudgetRepository? budgetRepo,
    TransactionRepository? txRepo,
    SeedBootstrapService? seedBootstrapService,
    BiometricPinService? biometricPinService,
    SecureStorageService? secureStorage,
    AnalyticsAggregationService? analytics,
    Future<void> Function()? onPersistedMutation,
  })  : _dbManager = dbManager,
        _profileRepo = profileRepo,
        _walletRepo = walletRepo,
        _budgetRepo = budgetRepo,
        _txRepo = txRepo,
        _seedBootstrapService = seedBootstrapService,
        _biometricPinService = biometricPinService,
        _secureStorage = secureStorage,
        _analytics = analytics ?? AnalyticsAggregationService(),
        _onPersistedMutation = onPersistedMutation;

  bool get _useDatabase =>
      _dbManager != null &&
      _dbManager.isOpen &&
      _activeUserId != null &&
      _profileRepo != null &&
      _walletRepo != null &&
      _budgetRepo != null &&
      _txRepo != null;

  String get _currentPeriodMonth {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    return '${now.year}-$m';
  }

  String get _todayIsoDate {
    final now = DateTime.now();
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '${now.year}-$m-$d';
  }

  bool get isAuthenticated => _isAuthenticated;
  bool get isDatabaseBacked => _useDatabase;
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
    if (_useDatabase) {
      final period = _currentPeriodMonth;
      final activeCategories = _budgetCategories.map((b) => b.category).toSet();
      final map = <String, double>{
        for (final bc in _budgetCategories) bc.category: 0.0,
      };
      for (final tx in _transactions) {
        if (tx.deletedAt == null &&
            tx.type == TransactionType.expense &&
            tx.transferGroupId == null &&
            tx.category != 'Transfer' &&
            tx.date.startsWith(period)) {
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
    if (_useDatabase) {
      return Money.toMajorDouble(
        _analytics.summarize(_transactions).incomeCentavos,
      );
    }
    return _transactions
        .where((t) =>
            !t.isSeed &&
            t.type == TransactionType.income &&
            t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amount);
  }

  double get userAddedExpense {
    if (_useDatabase) {
      return Money.toMajorDouble(
        _analytics.summarize(_transactions).expenseCentavos,
      );
    }
    return _transactions
        .where((t) =>
            !t.isSeed &&
            t.type == TransactionType.expense &&
            t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amount);
  }

  Future<void> loadFromDatabase(String userId) async {
    if (_dbManager == null || !_dbManager.isOpen) return;
    _activeUserId = userId;

    final bioPref =
        await _secureStorage?.read(SecureStorageService.biometricEnabledKey);
    final bioEnabled = bioPref == null ? true : bioPref == 'true';
    final pinEnabled = await _biometricPinService?.hasPinConfigured() ?? false;

    final profile = await _profileRepo?.loadProfile(userId);
    final settings = await _profileRepo?.loadSettings(
      userId,
      biometricEnabled: bioEnabled,
      pinEnabled: pinEnabled,
    );
    final wallets = await _walletRepo?.loadActiveWallets(userId) ?? [];
    final transactions = await _txRepo?.loadTransactions(userId) ?? [];
    final budgets =
        await _budgetRepo?.loadMonthlyBudgets(userId, _currentPeriodMonth) ??
            [];

    if (profile != null) _user = profile;
    if (settings != null) {
      _settings = settings;
      _hideBalance = settings.hideBalance;
    }
    _wallets = _putCashFirst(wallets);
    _transactions = transactions;
    _budgetCategories = budgets;
    _isAuthenticated = true;
    notifyListeners();
  }

  void _enqueueDbWrite(Future<void> Function(String userId) task) {
    final userId = _activeUserId;
    if (!_useDatabase || userId == null) return;
    _writeQueue = _writeQueue.then((_) async {
      if (!_useDatabase) return;
      await task(userId);
      if (_onPersistedMutation != null) {
        unawaited(_onPersistedMutation());
      }
    }).catchError((Object _) {
      // Errors surface via SyncController/repository logs without crashing UI state.
    });
  }

  Future<void> flushPendingWrites() => _writeQueue;

  void toggleHideBalance() {
    _hideBalance = !_hideBalance;
    _settings = _settings.copyWith(hideBalance: _hideBalance);
    notifyListeners();
    if (_useDatabase) {
      final snapshot = _settings;
      _enqueueDbWrite((_) => _profileRepo!.updateSettings(snapshot));
    }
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

  void resetForLogout() {
    _activeUserId = null;
    _isAuthenticated = false;
    _hideBalance = false;
    _user = SeedData.initialUser;
    _settings = SeedData.initialSettings;
    _wallets = List.of(SeedData.initialWallets);
    _transactions = List.of(SeedData.initialTransactions);
    _budgetCategories = List.of(SeedData.initialBudgetCategories);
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
    final timeLabel = '$hour12:$minute $period';
    final cleanAmount = amount.abs();
    final amountCentavos = Money.fromDouble(cleanAmount);
    final txId = _useDatabase
        ? UuidGenerator.v4()
        : 'tx-${now.microsecondsSinceEpoch}';

    final tx = TransactionModel(
      id: txId,
      userId: _activeUserId ?? '',
      title: title.trim(),
      amount: Money.toMajorDouble(amountCentavos),
      amountCentavos: amountCentavos,
      type: type,
      category: category,
      walletId: walletId,
      date: date,
      timeLabel: timeLabel,
      occurredAt: now.toUtc().toIso8601String(),
      notes: notes?.trim().isEmpty ?? true ? null : notes!.trim(),
      isSeed: false,
    );

    _wallets = _wallets.map((w) {
      if (w.id != walletId) return w;
      if (type == TransactionType.income) {
        return w.copyWith(
          balance: w.balance + tx.amount,
          totalReceived: w.totalReceived + tx.amount,
        );
      }
      return w.copyWith(
        balance: (w.balance - tx.amount).clamp(0, double.infinity),
        totalSpent: w.totalSpent + tx.amount,
      );
    }).toList();

    _transactions = [tx, ..._transactions]
      ..sort((a, b) => b.date.compareTo(a.date));

    notifyListeners();

    if (_useDatabase) {
      _enqueueDbWrite((userId) async {
        await _txRepo!.addTransaction(
          id: txId,
          userId: userId,
          title: tx.title,
          amountCentavos: amountCentavos,
          type: type,
          categoryName: category,
          walletId: walletId,
          date: date,
          timeLabel: timeLabel,
          notes: tx.notes,
        );
      });
    }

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

    if (_useDatabase) {
      _enqueueDbWrite((userId) async {
        await _txRepo!.softDeleteTransaction(
          userId: userId,
          transactionId: id,
        );
      });
    }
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
    final today = _useDatabase ? _todayIsoDate : '2026-12-03';
    final amountCentavos = Money.fromDouble(amount);
    final groupId = _useDatabase
        ? UuidGenerator.v4()
        : 'grp-${now.microsecondsSinceEpoch}';
    final outTxId = _useDatabase
        ? UuidGenerator.v4()
        : 'tx-out-${now.microsecondsSinceEpoch}';
    final inTxId = _useDatabase
        ? UuidGenerator.v4()
        : 'tx-in-${now.microsecondsSinceEpoch + 1}';

    final outTx = TransactionModel(
      id: outTxId,
      userId: _activeUserId ?? '',
      title: 'Transfer to ${dest.shortName}',
      amount: Money.toMajorDouble(amountCentavos),
      amountCentavos: amountCentavos,
      type: TransactionType.expense,
      category: 'Transfer',
      walletId: fromId,
      date: today,
      timeLabel: timeLabel,
      transferGroupId: groupId,
      notes: (note?.trim().isNotEmpty ?? false)
          ? note!.trim()
          : 'Moved from ${source.name} to ${dest.name}',
    );

    final inTx = TransactionModel(
      id: inTxId,
      userId: _activeUserId ?? '',
      title: 'Transfer from ${source.shortName}',
      amount: Money.toMajorDouble(amountCentavos),
      amountCentavos: amountCentavos,
      type: TransactionType.income,
      category: 'Transfer',
      walletId: toId,
      date: today,
      timeLabel: timeLabel,
      transferGroupId: groupId,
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

    if (_useDatabase) {
      _enqueueDbWrite((userId) async {
        await _txRepo!.transferFunds(
          transferGroupId: groupId,
          outTxId: outTxId,
          inTxId: inTxId,
          userId: userId,
          fromWalletId: fromId,
          toWalletId: toId,
          amountCentavos: amountCentavos,
          date: today,
          timeLabel: timeLabel,
          note: note,
        );
      });
    }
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
    final balCentavos = Money.fromDouble(safeBalance);
    final wallet = WalletModel(
      id: _useDatabase
          ? UuidGenerator.v4()
          : 'wallet-${DateTime.now().microsecondsSinceEpoch}',
      userId: _activeUserId ?? '',
      name: name.trim(),
      shortName: shortName.trim().isEmpty ? name.trim() : shortName.trim(),
      accountMask: accountMask.trim().isEmpty ? '•••• 0000' : accountMask.trim(),
      typeLabel: typeLabel,
      compactTypeLabel: compactTypeLabel,
      balance: Money.toMajorDouble(balCentavos),
      totalReceived: Money.toMajorDouble(balCentavos),
      totalSpent: 0,
      balanceCentavos: balCentavos,
      totalReceivedCentavos: balCentavos,
      totalSpentCentavos: 0,
      theme: theme,
      sortOrder: theme == WalletTheme.cash ? 0 : (_wallets.length + 1) * 10,
    );

    _wallets = _putCashFirst([..._wallets, wallet]);
    notifyListeners();

    if (_useDatabase) {
      _enqueueDbWrite((_) => _walletRepo!.createWallet(wallet));
    }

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

    if (_useDatabase) {
      final period = _currentPeriodMonth;
      final limitCentavos = Money.fromDouble(safeLimit);
      _enqueueDbWrite((userId) async {
        await _budgetRepo!.upsertBudgetLimit(
          userId: userId,
          categoryName: category,
          periodMonth: period,
          limitCentavos: limitCentavos,
        );
      });
    }
  }

  bool addExpenseCategory(String category, {double limit = 3000}) {
    final trimmed = category.trim();
    if (trimmed.isEmpty) return false;
    final exists = _budgetCategories
        .any((b) => b.category.toLowerCase() == trimmed.toLowerCase());
    if (exists) return false;

    final safeLimit = limit < 500 ? 500.0 : limit;
    final limitCentavos = Money.fromDouble(safeLimit);
    final period = _currentPeriodMonth;

    _budgetCategories = [
      ..._budgetCategories,
      BudgetCategoryModel(
        id: _useDatabase ? UuidGenerator.v4() : '',
        userId: _activeUserId ?? '',
        category: trimmed,
        periodMonth: period,
        baselineSpent: 0,
        limit: safeLimit,
        limitCentavos: limitCentavos,
      ),
    ];
    notifyListeners();

    if (_useDatabase) {
      _enqueueDbWrite((userId) async {
        await _budgetRepo!.upsertBudgetLimit(
          userId: userId,
          categoryName: trimmed,
          periodMonth: period,
          limitCentavos: limitCentavos,
        );
      });
    }
    return true;
  }

  void deleteExpenseCategory(String category) {
    if (_budgetCategories.length <= 1) return;
    _budgetCategories =
        _budgetCategories.where((b) => b.category != category).toList();
    notifyListeners();

    if (_useDatabase) {
      final period = _currentPeriodMonth;
      _enqueueDbWrite((userId) async {
        await _budgetRepo!.deleteBudgetCategory(
          userId: userId,
          categoryName: category,
          periodMonth: period,
        );
      });
    }
  }

  void updateUser({String? name, String? email}) {
    final nextName = name ?? _user.name;
    _user = _user.copyWith(
      name: nextName,
      email: email ?? _user.email,
      initials: _computeInitials(nextName),
    );
    notifyListeners();

    if (_useDatabase) {
      final snapshot = _user;
      _enqueueDbWrite((_) => _profileRepo!.updateProfile(snapshot));
    }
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

    if (biometricEnabled != null) {
      unawaited(
        _secureStorage?.write(
              SecureStorageService.biometricEnabledKey,
              biometricEnabled.toString(),
            ) ??
            Future.value(),
      );
    }

    if (_useDatabase) {
      final snapshot = _settings;
      _enqueueDbWrite((_) => _profileRepo!.updateSettings(snapshot));
    }
  }

  Future<void> resetDemoData() async {
    if (_useDatabase &&
        _seedBootstrapService != null &&
        _dbManager != null &&
        _dbManager.isOpen &&
        _activeUserId != null) {
      await _seedBootstrapService.seedDemoRecordsForUser(
        _dbManager.database,
        _activeUserId!,
      );
      await loadFromDatabase(_activeUserId!);
      return;
    }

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
