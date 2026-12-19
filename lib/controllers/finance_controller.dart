import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/errors/app_exception.dart';
import '../core/security/biometric_pin_service.dart';
import '../core/security/log_sanitizer.dart';
import '../core/security/secure_storage_service.dart';
import '../core/utils/uuid_generator.dart';
import '../data/seed_data.dart';
import '../data_sources/local/local_database_manager.dart';
import '../models/budget_category_model.dart';
import '../models/transaction_conflict_model.dart';
import '../models/transaction_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';
import '../repositories/budget_repository.dart';
import '../repositories/profile_repository.dart';
import '../repositories/transaction_repository.dart';
import '../repositories/wallet_repository.dart';
import '../services/analytics_aggregation_service.dart';
import '../services/seed_bootstrap_service.dart';

class _FinanceWalletEffect {
  int balance = 0;
  int received = 0;
  int spent = 0;
}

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
  List<WalletModel> _wallets = [];
  List<TransactionModel> _transactions = [];
  List<BudgetCategoryModel> _budgetCategories = [];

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
      _dbManager.activeUserId == _activeUserId &&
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

  int get totalBalanceCentavos =>
      _wallets.fold(0, (sum, wallet) => sum + wallet.balanceCentavos);

  Map<String, int> get categorySpentMap {
    if (_useDatabase) {
      final period = _currentPeriodMonth;
      final activeCategories = _budgetCategories.map((b) => b.category).toSet();
      final map = <String, int>{
        for (final bc in _budgetCategories) bc.category: 0,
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
            map[cat] = map[cat]! + tx.amountCentavos;
          }
        }
      }
      return map;
    }

    final seedIdsRemaining =
        _transactions.where((t) => t.isSeed).map((t) => t.id).toSet();
    final activeCategories = _budgetCategories.map((b) => b.category).toSet();

    final map = <String, int>{
      for (final bc in _budgetCategories) bc.category: bc.baselineSpentCentavos,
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
          final remaining = map[cat]! - seed.amountCentavos;
          map[cat] = remaining < 0 ? 0 : remaining;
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
          map[cat] = map[cat]! + tx.amountCentavos;
        }
      }
    }

    return map;
  }

  int get totalBudgetLimitCentavos =>
      _budgetCategories.fold(0, (sum, item) => sum + item.limitCentavos);

  int get totalBudgetSpentCentavos =>
      categorySpentMap.values.fold(0, (sum, value) => sum + value);

  int get remainingBudgetCentavos =>
      totalBudgetLimitCentavos - totalBudgetSpentCentavos;

  int get budgetUsagePercent {
    if (totalBudgetLimitCentavos <= 0) return 0;
    return ((totalBudgetSpentCentavos / totalBudgetLimitCentavos) * 100)
        .round();
  }

  int get userAddedIncomeCentavos {
    if (_useDatabase) {
      return _analytics.summarize(_transactions).incomeCentavos;
    }
    return _transactions
        .where((t) =>
            !t.isSeed &&
            t.type == TransactionType.income &&
            t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amountCentavos);
  }

  int get userAddedExpenseCentavos {
    if (_useDatabase) {
      return _analytics.summarize(_transactions).expenseCentavos;
    }
    return _transactions
        .where((t) =>
            !t.isSeed &&
            t.type == TransactionType.expense &&
            t.category != 'Transfer')
        .fold(0, (sum, t) => sum + t.amountCentavos);
  }

  Future<void> loadFromDatabase(String userId) async {
    if (_dbManager == null || !_dbManager.isOpen) {
      throw StateError('Cannot load finance data without an open database.');
    }
    if (_dbManager.activeUserId != userId) {
      _clearAccountData();
      throw StateError('The open local database does not belong to this user.');
    }
    _clearAccountData();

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
    _activeUserId = userId;
    _isAuthenticated = true;
    notifyListeners();
  }

  Future<List<TransactionConflictModel>> loadOpenTransactionConflicts() {
    final userId = _activeUserId;
    if (!_useDatabase || userId == null || _txRepo == null) {
      return Future.value(const []);
    }
    return _txRepo.loadOpenConflicts(userId);
  }

  Future<void> resolveTransactionConflict({
    required String mutationId,
    required bool keepLocal,
  }) async {
    final userId = _activeUserId;
    if (!_useDatabase || userId == null || _txRepo == null) {
      throw StateError('Transaction conflicts are unavailable.');
    }
    await _writeQueue;
    await _txRepo.resolveConflict(
      userId: userId,
      mutationId: mutationId,
      keepLocal: keepLocal,
    );
    await loadFromDatabase(userId);
    if (keepLocal) {
      await _onPersistedMutation?.call();
    }
  }

  void _clearAccountData() {
    _activeUserId = null;
    _user = SeedData.initialUser;
    _settings = SeedData.initialSettings;
    _wallets = [];
    _transactions = [];
    _budgetCategories = [];
    _hideBalance = false;
    _isAuthenticated = false;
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
    }).catchError((Object e) {
      LogSanitizer.logSafe(
        'FinanceController',
        'Local database write failed (${e.runtimeType}).',
      );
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
    required int amountCentavos,
    required TransactionType type,
    required String category,
    required String walletId,
    required String date,
    String? notes,
  }) {
    if (amountCentavos <= 0) {
      throw const ValidationException('Amount must be greater than zero.');
    }
    final walletIndex = _wallets.indexWhere((wallet) => wallet.id == walletId);
    if (walletIndex < 0) {
      throw const ValidationException('Selected wallet could not be found.');
    }
    final wallet = _wallets[walletIndex];
    if (type == TransactionType.expense &&
        wallet.balanceCentavos < amountCentavos) {
      throw const ValidationException('Insufficient wallet balance.');
    }

    final now = DateTime.now();
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final minute = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    final timeLabel = '$hour12:$minute $period';
    final txId = _useDatabase ? UuidGenerator.v4() : UuidGenerator.v4();

    final tx = TransactionModel(
      id: txId,
      userId: _activeUserId ?? '',
      title: title.trim(),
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
          balanceCentavos: w.balanceCentavos + amountCentavos,
          totalReceivedCentavos: w.totalReceivedCentavos + amountCentavos,
        );
      }
      return w.copyWith(
        balanceCentavos: w.balanceCentavos - amountCentavos,
        totalSpentCentavos: w.totalSpentCentavos + amountCentavos,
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

  Future<TransactionModel> updateTransaction({
    required String transactionId,
    required String title,
    required int amountCentavos,
    required TransactionType type,
    required String category,
    required String walletId,
    required String date,
    String? notes,
  }) async {
    if (amountCentavos <= 0 || title.trim().isEmpty || date.trim().isEmpty) {
      throw const ValidationException(
        'Enter a valid amount, description, and date.',
      );
    }

    final transactionIndex =
        _transactions.indexWhere((item) => item.id == transactionId);
    if (transactionIndex == -1) {
      throw const ValidationException(
        'This transaction is no longer available for editing.',
      );
    }
    final current = _transactions[transactionIndex];
    if (current.deletedAt != null) {
      throw const ValidationException(
        'This transaction is no longer available for editing.',
      );
    }
    if (current.transferGroupId != null) {
      throw const ValidationException(
        'Linked transfer entries cannot be edited one at a time.',
      );
    }

    if (_useDatabase) {
      final userId = _activeUserId!;
      await _writeQueue;
      final updated = await _txRepo!.updateTransaction(
        userId: userId,
        transactionId: transactionId,
        title: title,
        amountCentavos: amountCentavos,
        type: type,
        categoryName: category,
        walletId: walletId,
        date: date,
        notes: notes,
      );
      await loadFromDatabase(userId);
      await _onPersistedMutation?.call();
      return updated;
    }

    final cleanNotes = (notes?.trim().isEmpty ?? true) ? null : notes!.trim();
    final updated = TransactionModel(
      id: current.id,
      userId: current.userId,
      title: title.trim(),
      amountCentavos: amountCentavos,
      type: type,
      category: category,
      categoryId: current.categoryId,
      walletId: walletId,
      date: date,
      timeLabel: current.timeLabel,
      occurredAt: current.occurredAt,
      notes: cleanNotes,
      transferGroupId: null,
      isSeed: current.isSeed,
      createdAt: current.createdAt,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      syncStatus: current.syncStatus,
      version: current.version + 1,
    );
    final walletIndex = _wallets.indexWhere((wallet) => wallet.id == walletId);
    if (walletIndex == -1) {
      throw const ValidationException('Selected wallet could not be found.');
    }

    final effects = <String, _FinanceWalletEffect>{};
    void addEffect(TransactionModel transaction, int multiplier) {
      final effect = effects.putIfAbsent(
        transaction.walletId,
        _FinanceWalletEffect.new,
      );
      final amount = multiplier * transaction.amountCentavos;
      if (transaction.type == TransactionType.income) {
        effect.balance += amount;
        effect.received += amount;
      } else {
        effect.balance -= amount;
        effect.spent += amount;
      }
    }

    addEffect(current, -1);
    addEffect(updated, 1);
    _wallets = _wallets.map((wallet) {
      final effect = effects[wallet.id];
      if (effect == null) return wallet;
      final balance = wallet.balanceCentavos + effect.balance;
      final received = wallet.totalReceivedCentavos + effect.received;
      final spent = wallet.totalSpentCentavos + effect.spent;
      if (balance < 0 || received < 0 || spent < 0) {
        throw const ValidationException(
          'This transaction change would create an invalid wallet balance.',
        );
      }
      return wallet.copyWith(
        balanceCentavos: balance,
        totalReceivedCentavos: received,
        totalSpentCentavos: spent,
      );
    }).toList();
    _transactions[transactionIndex] = updated;
    notifyListeners();
    return updated;
  }

  void deleteTransaction(String id) {
    final index = _transactions.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final target = _transactions[index];
    final transactionsToDelete = target.transferGroupId == null
        ? [target]
        : _transactions
            .where((t) => t.transferGroupId == target.transferGroupId)
            .toList();
    if (transactionsToDelete.length !=
        (target.transferGroupId == null ? 1 : 2)) {
      return;
    }
    if (target.transferGroupId != null) {
      final outgoing = transactionsToDelete
          .where((t) => t.type == TransactionType.expense)
          .toList();
      final incoming = transactionsToDelete
          .where((t) => t.type == TransactionType.income)
          .toList();
      if (outgoing.length != 1 ||
          incoming.length != 1 ||
          outgoing.single.amountCentavos != incoming.single.amountCentavos ||
          outgoing.single.walletId == incoming.single.walletId) {
        return;
      }
    }

    for (final transaction in transactionsToDelete) {
      _wallets = _wallets.map((w) {
        if (w.id != transaction.walletId) return w;
        if (transaction.type == TransactionType.income) {
          final received = w.totalReceivedCentavos - transaction.amountCentavos;
          return w.copyWith(
            balanceCentavos: w.balanceCentavos - transaction.amountCentavos,
            totalReceivedCentavos: received < 0 ? 0 : received,
          );
        }
        final spent = w.totalSpentCentavos - transaction.amountCentavos;
        return w.copyWith(
          balanceCentavos: w.balanceCentavos + transaction.amountCentavos,
          totalSpentCentavos: spent < 0 ? 0 : spent,
        );
      }).toList();
    }

    final idsToDelete = transactionsToDelete.map((t) => t.id).toSet();
    _transactions =
        _transactions.where((t) => !idsToDelete.contains(t.id)).toList();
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
    required int amountCentavos,
    String? note,
  }) {
    if (fromId == toId || amountCentavos <= 0) return false;
    final source = _wallets
        .cast<WalletModel?>()
        .firstWhere((w) => w?.id == fromId, orElse: () => null);
    final dest = _wallets
        .cast<WalletModel?>()
        .firstWhere((w) => w?.id == toId, orElse: () => null);
    if (source == null ||
        dest == null ||
        source.balanceCentavos < amountCentavos) {
      return false;
    }

    final now = DateTime.now();
    final hour12 = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final minute = now.minute.toString().padLeft(2, '0');
    final period = now.hour >= 12 ? 'PM' : 'AM';
    final timeLabel = '$hour12:$minute $period';
    final today = _useDatabase ? _todayIsoDate : '2026-12-03';
    final groupId = _useDatabase ? UuidGenerator.v4() : UuidGenerator.v4();
    final outTxId = _useDatabase ? UuidGenerator.v4() : UuidGenerator.v4();
    final inTxId = _useDatabase ? UuidGenerator.v4() : UuidGenerator.v4();

    final outTx = TransactionModel(
      id: outTxId,
      userId: _activeUserId ?? '',
      title: 'Transfer to ${dest.shortName}',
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
          balanceCentavos: w.balanceCentavos - amountCentavos,
          totalSpentCentavos: w.totalSpentCentavos + amountCentavos,
        );
      }
      if (w.id == toId) {
        return w.copyWith(
          balanceCentavos: w.balanceCentavos + amountCentavos,
          totalReceivedCentavos: w.totalReceivedCentavos + amountCentavos,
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
    required int balanceCentavos,
    required WalletTheme theme,
  }) {
    final safeBalanceCentavos = balanceCentavos < 0 ? 0 : balanceCentavos;
    final wallet = WalletModel(
      id: UuidGenerator.v4(),
      userId: _activeUserId ?? '',
      name: name.trim(),
      shortName: shortName.trim().isEmpty ? name.trim() : shortName.trim(),
      accountMask:
          accountMask.trim().isEmpty ? '•••• 0000' : accountMask.trim(),
      typeLabel: typeLabel,
      compactTypeLabel: compactTypeLabel,
      balanceCentavos: safeBalanceCentavos,
      totalReceivedCentavos: safeBalanceCentavos,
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

  void updateBudgetLimit(String category, int limitCentavos) {
    final safeLimitCentavos = limitCentavos < 50000 ? 50000 : limitCentavos;
    _budgetCategories = _budgetCategories
        .map((b) => b.category == category
            ? b.copyWith(limitCentavos: safeLimitCentavos)
            : b)
        .toList();
    notifyListeners();

    if (_useDatabase) {
      final period = _currentPeriodMonth;
      _enqueueDbWrite((userId) async {
        await _budgetRepo!.upsertBudgetLimit(
          userId: userId,
          categoryName: category,
          periodMonth: period,
          limitCentavos: safeLimitCentavos,
        );
      });
    }
  }

  bool addExpenseCategory(
    String category, {
    int limitCentavos = 300000,
  }) {
    final trimmed = category.trim();
    if (trimmed.isEmpty) return false;
    final exists = _budgetCategories
        .any((b) => b.category.toLowerCase() == trimmed.toLowerCase());
    if (exists) return false;

    final safeLimitCentavos = limitCentavos < 50000 ? 50000 : limitCentavos;
    final period = _currentPeriodMonth;

    _budgetCategories = [
      ..._budgetCategories,
      BudgetCategoryModel(
        id: _useDatabase ? UuidGenerator.v4() : '',
        userId: _activeUserId ?? '',
        category: trimmed,
        periodMonth: period,
        baselineSpentCentavos: 0,
        limitCentavos: safeLimitCentavos,
      ),
    ];
    notifyListeners();

    if (_useDatabase) {
      _enqueueDbWrite((userId) async {
        await _budgetRepo!.upsertBudgetLimit(
          userId: userId,
          categoryName: trimmed,
          periodMonth: period,
          limitCentavos: safeLimitCentavos,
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
    final parts =
        name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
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
