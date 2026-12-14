import 'dart:convert';

import 'package:sqflite_sqlcipher/sqflite.dart';

import '../core/utils/uuid_generator.dart';
import '../data/seed_data.dart';
import '../data_sources/local/daos/budget_dao.dart';
import '../data_sources/local/daos/category_dao.dart';
import '../data_sources/local/daos/profile_dao.dart';
import '../data_sources/local/daos/sync_queue_dao.dart';
import '../data_sources/local/daos/transaction_dao.dart';
import '../data_sources/local/daos/wallet_dao.dart';
import '../models/budget_category_model.dart';
import '../models/category_model.dart';
import '../models/sync_mutation_model.dart';
import '../models/user_model.dart';
import '../models/wallet_model.dart';

class SeedBootstrapService {
  final ProfileDao _profileDao;
  final WalletDao _walletDao;
  final CategoryDao _categoryDao;
  final BudgetDao _budgetDao;
  final TransactionDao _transactionDao;
  final SyncQueueDao _syncQueueDao;

  SeedBootstrapService({
    required ProfileDao profileDao,
    required WalletDao walletDao,
    required CategoryDao categoryDao,
    required BudgetDao budgetDao,
    required TransactionDao transactionDao,
    required SyncQueueDao syncQueueDao,
  })  : _profileDao = profileDao,
        _walletDao = walletDao,
        _categoryDao = categoryDao,
        _budgetDao = budgetDao,
        _transactionDao = transactionDao,
        _syncQueueDao = syncQueueDao;

  Future<void> ensureMinimumLocalDefaults(
    Database db, {
    required String userId,
    required String fullName,
    required String email,
    required String initials,
  }) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final month = nowIso.substring(0, 7);

    await db.transaction((txn) async {
      final profile = await _profileDao.getProfile(txn, userId);
      if (profile == null) {
        await _profileDao.upsertProfile(
          txn,
          UserProfileModel(
            id: userId,
            name: fullName,
            email: email,
            initials: initials,
            createdAt: nowIso,
            updatedAt: nowIso,
            syncStatus: LocalSyncStatus.synced,
          ),
        );
      }

      final settings = await _profileDao.getSettings(txn, userId);
      if (settings == null) {
        await _profileDao.upsertSettings(
          txn,
          UserSettingsModel(
            userId: userId,
            currency: 'PHP (₱)',
            notificationsEnabled: true,
            biometricEnabled: true,
            pinEnabled: true,
            darkMode: false,
            updatedAt: nowIso,
            syncStatus: LocalSyncStatus.synced,
          ),
        );
      }

      final existingWallets = await _walletDao.getActiveWallets(txn, userId);
      if (existingWallets.isEmpty) {
        final cash = WalletModel(
          id: UuidGenerator.v4(),
          userId: userId,
          name: 'Cash Wallet',
          shortName: 'Cash',
          accountMask: 'Physical PHP',
          typeLabel: 'On Hand',
          compactTypeLabel: 'Physical',
          balance: 0,
          totalReceived: 0,
          totalSpent: 0,
          balanceCentavos: 0,
          totalReceivedCentavos: 0,
          totalSpentCentavos: 0,
          theme: WalletTheme.cash,
          sortOrder: 0,
          createdAt: nowIso,
          updatedAt: nowIso,
          syncStatus: LocalSyncStatus.pending,
        );
        await _walletDao.upsertWallet(txn, cash);
        await _syncQueueDao.enqueue(
          txn,
          SyncMutationModel(
            id: UuidGenerator.v4(),
            entityType: SyncEntityType.wallet,
            entityId: cash.id,
            operation: SyncOperation.upsert,
            payloadJson: jsonEncode(cash.toRemotePayload()),
            createdAt: nowIso,
          ),
        );
      }

      final existingCategories =
          await _categoryDao.getActiveCategories(txn, userId);
      if (existingCategories.isEmpty) {
        final defaults = <(String name, String kind, String icon, bool sys)>[
          ('Food', 'expense', 'restaurant', false),
          ('Grocery', 'expense', 'shopping_cart', false),
          ('Shopping', 'expense', 'shopping_bag', false),
          ('Transportation', 'expense', 'directions_car', false),
          ('Others', 'expense', 'category', false),
          ('Income', 'income', 'payments', true),
          ('Transfer', 'transfer', 'swap_horiz', true),
        ];

        for (final item in defaults) {
          final cat = CategoryModel(
            id: UuidGenerator.v4(),
            userId: userId,
            name: item.$1,
            kind: item.$2,
            iconKey: item.$3,
            isSystem: item.$4,
            createdAt: nowIso,
            updatedAt: nowIso,
            syncStatus: LocalSyncStatus.pending,
          );
          await _categoryDao.upsertCategory(txn, cat);
          await _syncQueueDao.enqueue(
            txn,
            SyncMutationModel(
              id: UuidGenerator.v4(),
              entityType: SyncEntityType.category,
              entityId: cat.id,
              operation: SyncOperation.upsert,
              payloadJson: jsonEncode(cat.toRemotePayload()),
              createdAt: nowIso,
            ),
          );

          if (!item.$4) {
            final seedBudget = SeedData.initialBudgetCategories.firstWhere(
              (b) => b.category == item.$1,
              orElse: () => BudgetCategoryModel(
                category: item.$1,
                baselineSpent: 0,
                limit: 3000,
              ),
            );
            final budget = BudgetCategoryModel(
              id: UuidGenerator.v4(),
              userId: userId,
              categoryId: cat.id,
              category: cat.name,
              periodMonth: month,
              baselineSpent: 0,
              limit: seedBudget.limit,
              limitCentavos: seedBudget.limitCentavos,
              createdAt: nowIso,
              updatedAt: nowIso,
              syncStatus: LocalSyncStatus.pending,
            );
            await _budgetDao.upsertBudget(txn, budget);
            await _syncQueueDao.enqueue(
              txn,
              SyncMutationModel(
                id: UuidGenerator.v4(),
                entityType: SyncEntityType.budget,
                entityId: budget.id,
                operation: SyncOperation.upsert,
                payloadJson: jsonEncode(budget.toRemotePayload()),
                createdAt: nowIso,
              ),
            );
          }
        }
      }
    });
  }

  /// Restores local sample data if explicitly requested from Help & Support.
  Future<void> seedDemoRecordsForUser(Database db, String userId) async {
    final nowIso = DateTime.now().toUtc().toIso8601String();
    await db.transaction((txn) async {
      final walletIdMap = <String, String>{};
      for (var i = 0; i < SeedData.initialWallets.length; i++) {
        final w = SeedData.initialWallets[i];
        final id = UuidGenerator.v4();
        walletIdMap[w.id] = id;
        final model = w.copyWith(
          id: id,
          userId: userId,
          sortOrder: w.theme == WalletTheme.cash ? 0 : (i + 1) * 10,
          createdAt: nowIso,
          updatedAt: nowIso,
          syncStatus: LocalSyncStatus.pending,
        );
        await _walletDao.upsertWallet(txn, model);
      }

      final cats = await _categoryDao.getActiveCategories(txn, userId);
      final catIdByName = {
        for (final c in cats) c.name.toLowerCase(): c.id,
      };
      final fallbackCatId = cats.isNotEmpty ? cats.first.id : UuidGenerator.v4();

      for (final tx in SeedData.initialTransactions) {
        final resolvedWallet =
            walletIdMap[tx.walletId] ?? walletIdMap.values.first;
        final resolvedCat =
            catIdByName[tx.category.toLowerCase()] ?? fallbackCatId;
        await _transactionDao.upsertTransaction(
          txn,
          tx.copyWith(
            id: UuidGenerator.v4(),
            userId: userId,
            walletId: resolvedWallet,
            categoryId: resolvedCat,
            occurredAt: '${tx.date}T12:00:00Z',
            createdAt: nowIso,
            updatedAt: nowIso,
            syncStatus: LocalSyncStatus.pending,
          ),
        );
      }
    });
  }
}
