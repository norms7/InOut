import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/models/sync_mutation_model.dart';
import 'package:inout_finance/models/transaction_conflict_model.dart';
import 'package:inout_finance/models/transaction_model.dart';
import 'package:inout_finance/models/wallet_model.dart';
import 'package:inout_finance/widgets/transaction_conflict_card.dart';

void main() {
  testWidgets('shows both transaction versions and exposes explicit choices',
      (tester) async {
    var keptLocal = false;
    var usedRemote = false;
    final conflict = TransactionConflictModel(
      mutationId: 'mutation',
      entityId: 'transaction',
      operation: SyncOperation.upsert,
      remoteVersion: 4,
      createdAt: '2026-01-02T00:00:00Z',
      localTransaction: _transaction(
        title: 'Local lunch',
        amountCentavos: 123,
      ),
      remoteTransaction: _transaction(
        title: 'Server lunch',
        amountCentavos: 456,
      ),
    );
    const wallet = WalletModel(
      id: 'wallet',
      name: 'Cash wallet',
      shortName: 'Cash',
      accountMask: '',
      typeLabel: 'Cash',
      compactTypeLabel: 'Cash',
      balanceCentavos: 1000,
      totalReceivedCentavos: 0,
      totalSpentCentavos: 0,
      theme: WalletTheme.cash,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionConflictCard(
            conflict: conflict,
            wallets: const [wallet],
            resolving: false,
            onKeepLocal: () => keptLocal = true,
            onUseRemote: () => usedRemote = true,
          ),
        ),
      ),
    );

    expect(find.textContaining('Local lunch'), findsOneWidget);
    expect(find.textContaining('Server lunch'), findsOneWidget);
    expect(
      find.textContaining('Cash wallet • 2026-01-01'),
      findsNWidgets(2),
    );
    expect(find.text('Keep this version'), findsOneWidget);
    expect(find.text('Use server version'), findsOneWidget);

    await tester.tap(find.text('Keep this version'));
    await tester.tap(find.text('Use server version'));
    expect(keptLocal, isTrue);
    expect(usedRemote, isTrue);
  });

  testWidgets('does not offer one-sided resolution for linked transfers',
      (tester) async {
    final conflict = TransactionConflictModel(
      mutationId: 'mutation',
      entityId: 'transaction',
      operation: SyncOperation.upsert,
      remoteVersion: 4,
      createdAt: '2026-01-02T00:00:00Z',
      localTransaction: _transaction(transferGroupId: 'transfer'),
      remoteTransaction: _transaction(transferGroupId: 'transfer'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionConflictCard(
            conflict: conflict,
            wallets: const [],
            resolving: false,
            onKeepLocal: () {},
            onUseRemote: () {},
          ),
        ),
      ),
    );

    expect(
      find.text(
        'This linked transfer is preserved and cannot be resolved one leg at a time.',
      ),
      findsOneWidget,
    );
    expect(find.text('Keep this version'), findsNothing);
    expect(find.text('Use server version'), findsNothing);
  });

  testWidgets('shows both paired-transfer versions and atomic choices',
      (tester) async {
    var keptLocal = false;
    var usedRemote = false;
    final conflict = TransactionConflictModel(
      mutationId: 'transfer-mutation',
      entityId: 'transfer-group',
      entityType: SyncEntityType.transferPair,
      operation: SyncOperation.delete,
      remoteVersion: 8,
      createdAt: '2026-01-02T00:00:00Z',
      localTransaction: null,
      remoteTransaction: null,
      localTransferTransactions: [
        _transfer(
          id: 'outgoing',
          type: TransactionType.expense,
          walletId: 'cash',
          deleted: true,
        ),
        _transfer(
          id: 'incoming',
          type: TransactionType.income,
          walletId: 'bank',
          deleted: true,
        ),
      ],
      remoteTransferTransactions: [
        _transfer(
          id: 'outgoing',
          type: TransactionType.expense,
          walletId: 'cash',
          deleted: false,
          version: 5,
        ),
        _transfer(
          id: 'incoming',
          type: TransactionType.income,
          walletId: 'bank',
          deleted: false,
          version: 8,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionConflictCard(
            conflict: conflict,
            wallets: const [],
            resolving: false,
            onKeepLocal: () => keptLocal = true,
            onUseRemote: () => usedRemote = true,
          ),
        ),
      ),
    );

    expect(
        find.text('Paired transfer changed on another device'), findsOneWidget);
    expect(find.textContaining('Sent ₱3.00'), findsNWidgets(2));
    expect(find.textContaining('Received ₱3.00'), findsNWidgets(2));
    expect(find.text('Keep local deletion'), findsOneWidget);
    expect(find.text('Use server pair'), findsOneWidget);

    await tester.tap(find.text('Keep local deletion'));
    await tester.tap(find.text('Use server pair'));
    expect(keptLocal, isTrue);
    expect(usedRemote, isTrue);
  });

  testWidgets('does not offer choices for an incomplete transfer snapshot',
      (tester) async {
    final conflict = TransactionConflictModel(
      mutationId: 'transfer-mutation',
      entityId: 'transfer-group',
      entityType: SyncEntityType.transferPair,
      operation: SyncOperation.delete,
      remoteVersion: 8,
      createdAt: '2026-01-02T00:00:00Z',
      localTransaction: null,
      remoteTransaction: null,
      localTransferTransactions: [
        _transfer(
          id: 'outgoing',
          type: TransactionType.expense,
          walletId: 'cash',
          deleted: true,
        ),
        _transfer(
          id: 'incoming',
          type: TransactionType.income,
          walletId: 'bank',
          deleted: true,
        ),
      ],
      remoteTransferTransactions: [
        _transfer(
          id: 'outgoing',
          type: TransactionType.expense,
          walletId: 'cash',
          deleted: false,
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TransactionConflictCard(
            conflict: conflict,
            wallets: const [],
            resolving: false,
            onKeepLocal: () {},
            onUseRemote: () {},
          ),
        ),
      ),
    );

    expect(
      find.textContaining('A safe choice requires both matching transfer legs'),
      findsOneWidget,
    );
    expect(find.text('Keep local deletion'), findsNothing);
    expect(find.text('Use server pair'), findsNothing);
  });
}

TransactionModel _transaction({
  String title = 'Transaction',
  int amountCentavos = 100,
  String? transferGroupId,
}) {
  return TransactionModel(
    id: 'transaction',
    userId: 'user',
    title: title,
    amountCentavos: amountCentavos,
    type: TransactionType.expense,
    category: 'Food',
    categoryId: 'food',
    walletId: 'wallet',
    date: '2026-01-01',
    timeLabel: '12:00 PM',
    transferGroupId: transferGroupId,
  );
}

TransactionModel _transfer({
  required String id,
  required TransactionType type,
  required String walletId,
  required bool deleted,
  int version = 4,
}) {
  return TransactionModel(
    id: id,
    userId: 'user',
    title: 'Transfer',
    amountCentavos: 300,
    type: type,
    category: 'Transfer',
    categoryId: 'transfer',
    walletId: walletId,
    date: '2026-01-01',
    timeLabel: '12:00 PM',
    transferGroupId: 'transfer-group',
    deletedAt: deleted ? '2026-01-02T00:00:00Z' : null,
    version: version,
  );
}
