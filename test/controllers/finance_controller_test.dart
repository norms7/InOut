import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/controllers/finance_controller.dart';
import 'package:inout_finance/core/errors/app_exception.dart';
import 'package:inout_finance/core/security/crypto_key_service.dart';
import 'package:inout_finance/core/security/secure_storage_service.dart';
import 'package:inout_finance/data_sources/local/local_database_manager.dart';
import 'package:inout_finance/models/transaction_model.dart';
import 'package:inout_finance/models/wallet_model.dart';

class _FakeDatabaseManager extends LocalDatabaseManager {
  _FakeDatabaseManager(CryptoKeyService cryptoKeyService)
      : super(cryptoKeyService);

  String? userId;

  @override
  bool get isOpen => true;

  @override
  String? get activeUserId => userId;
}

void main() {
  group('FinanceController', () {
    late FinanceController controller;

    setUp(() {
      controller = FinanceController();
    });

    tearDown(() {
      controller.dispose();
    });

    test('rejects an expense exceeding the wallet balance', () {
      final wallet = controller.addWallet(
        name: 'Cash',
        shortName: 'Cash',
        accountMask: 'Physical PHP',
        typeLabel: 'On Hand',
        compactTypeLabel: 'Physical',
        balanceCentavos: 10000,
        theme: WalletTheme.cash,
      );

      expect(
        () => controller.addTransaction(
          title: 'Too much',
          amountCentavos: 10001,
          type: TransactionType.expense,
          category: 'Food',
          walletId: wallet.id,
          date: '2026-12-19',
        ),
        throwsA(isA<ValidationException>()),
      );
      expect(controller.wallets.single.balanceCentavos, 10000);
      expect(controller.transactions, isEmpty);
    });

    test('rejects a transfer exceeding the source wallet balance', () {
      final source = controller.addWallet(
        name: 'Cash',
        shortName: 'Cash',
        accountMask: 'Physical PHP',
        typeLabel: 'On Hand',
        compactTypeLabel: 'Physical',
        balanceCentavos: 10000,
        theme: WalletTheme.cash,
      );
      final destination = controller.addWallet(
        name: 'GCash',
        shortName: 'GCash',
        accountMask: '•••• 1234',
        typeLabel: 'Digital Wallet',
        compactTypeLabel: 'Wallet',
        balanceCentavos: 1000,
        theme: WalletTheme.gcash,
      );

      expect(
        controller.transferFunds(
          fromId: source.id,
          toId: destination.id,
          amountCentavos: 10001,
        ),
        isFalse,
      );
      expect(controller.transactions, isEmpty);
      expect(
          controller.wallets
              .firstWhere((w) => w.id == source.id)
              .balanceCentavos,
          10000);
      expect(
        controller.wallets
            .firstWhere((w) => w.id == destination.id)
            .balanceCentavos,
        1000,
      );
    });

    test('records an expense and transfer in exact centavos', () {
      final source = controller.addWallet(
        name: 'Cash',
        shortName: 'Cash',
        accountMask: 'Physical PHP',
        typeLabel: 'On Hand',
        compactTypeLabel: 'Physical',
        balanceCentavos: 10000,
        theme: WalletTheme.cash,
      );
      final destination = controller.addWallet(
        name: 'GCash',
        shortName: 'GCash',
        accountMask: '•••• 1234',
        typeLabel: 'Digital Wallet',
        compactTypeLabel: 'Wallet',
        balanceCentavos: 1000,
        theme: WalletTheme.gcash,
      );

      controller.addTransaction(
        title: 'Lunch',
        amountCentavos: 250,
        type: TransactionType.expense,
        category: 'Food',
        walletId: source.id,
        date: '2026-12-19',
      );
      expect(controller.wallets.first.balanceCentavos, 9750);
      expect(controller.userAddedExpenseCentavos, 250);

      expect(
        controller.transferFunds(
          fromId: source.id,
          toId: destination.id,
          amountCentavos: 3000,
        ),
        isTrue,
      );
      final sourceAfter =
          controller.wallets.firstWhere((w) => w.id == source.id);
      final destinationAfter =
          controller.wallets.firstWhere((w) => w.id == destination.id);

      expect(sourceAfter.balanceCentavos, 6750);
      expect(destinationAfter.balanceCentavos, 4000);
      expect(controller.userAddedIncomeCentavos, 0);
      expect(controller.userAddedExpenseCentavos, 250);
    });

    test('edits a transaction and recalculates both wallet balances', () async {
      final source = controller.addWallet(
        name: 'Cash',
        shortName: 'Cash',
        accountMask: 'Physical PHP',
        typeLabel: 'On Hand',
        compactTypeLabel: 'Physical',
        balanceCentavos: 10000,
        theme: WalletTheme.cash,
      );
      final destination = controller.addWallet(
        name: 'GCash',
        shortName: 'GCash',
        accountMask: '•••• 1234',
        typeLabel: 'Digital Wallet',
        compactTypeLabel: 'Wallet',
        balanceCentavos: 1000,
        theme: WalletTheme.gcash,
      );
      final created = controller.addTransaction(
        title: 'Lunch',
        amountCentavos: 250,
        type: TransactionType.expense,
        category: 'Food',
        walletId: source.id,
        date: '2026-12-19',
        notes: 'Original note',
      );

      final edited = await controller.updateTransaction(
        transactionId: created.id,
        title: 'Refund',
        amountCentavos: 320,
        type: TransactionType.income,
        category: 'Income',
        walletId: destination.id,
        date: '2026-12-20',
        notes: null,
      );

      expect(edited.id, created.id);
      expect(edited.title, 'Refund');
      expect(edited.amountCentavos, 320);
      expect(edited.notes, isNull);
      expect(controller.transactions.single.id, created.id);
      expect(
        controller.wallets.firstWhere((w) => w.id == source.id).balanceCentavos,
        10000,
      );
      expect(
        controller.wallets
            .firstWhere((w) => w.id == source.id)
            .totalSpentCentavos,
        0,
      );
      expect(
        controller.wallets
            .firstWhere((w) => w.id == destination.id)
            .balanceCentavos,
        1320,
      );
      expect(
        controller.wallets
            .firstWhere((w) => w.id == destination.id)
            .totalReceivedCentavos,
        1320,
      );
    });

    test('deletes both transfer legs and reverses both wallet balances', () {
      final source = controller.addWallet(
        name: 'Cash',
        shortName: 'Cash',
        accountMask: 'Physical PHP',
        typeLabel: 'On Hand',
        compactTypeLabel: 'Physical',
        balanceCentavos: 10000,
        theme: WalletTheme.cash,
      );
      final destination = controller.addWallet(
        name: 'GCash',
        shortName: 'GCash',
        accountMask: '•••• 1234',
        typeLabel: 'Digital Wallet',
        compactTypeLabel: 'Wallet',
        balanceCentavos: 1000,
        theme: WalletTheme.gcash,
      );

      expect(
        controller.transferFunds(
          fromId: source.id,
          toId: destination.id,
          amountCentavos: 3000,
        ),
        isTrue,
      );
      final transfer = controller.transactions.firstWhere(
        (tx) => tx.transferGroupId != null,
      );
      controller.deleteTransaction(transfer.id);

      expect(
        controller.transactions
            .where((tx) => tx.transferGroupId == transfer.transferGroupId),
        isEmpty,
      );
      expect(
        controller.wallets.firstWhere((w) => w.id == source.id).balanceCentavos,
        10000,
      );
      expect(
        controller.wallets
            .firstWhere((w) => w.id == destination.id)
            .balanceCentavos,
        1000,
      );
      expect(controller.userAddedIncomeCentavos, 0);
      expect(controller.userAddedExpenseCentavos, 0);
    });

    test('clears cached finance data before loading another account', () async {
      final storage = SecureStorageService(
        store: InMemorySecureKeyValueStore(),
      );
      final manager = _FakeDatabaseManager(CryptoKeyService(storage))
        ..userId = 'user-a';
      final accountController = FinanceController(dbManager: manager);
      addTearDown(accountController.dispose);

      await accountController.loadFromDatabase('user-a');
      accountController.addWallet(
        name: 'Private wallet',
        shortName: 'Private',
        accountMask: '•••• 0000',
        typeLabel: 'Custom',
        compactTypeLabel: 'Custom',
        balanceCentavos: 4200,
        theme: WalletTheme.custom,
      );
      expect(accountController.wallets, hasLength(1));

      manager.userId = 'user-b';
      await accountController.loadFromDatabase('user-b');

      expect(accountController.wallets, isEmpty);
      expect(accountController.transactions, isEmpty);
    });
  });
}
