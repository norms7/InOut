import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/models/transaction_model.dart';
import 'package:inout_finance/widgets/transaction_detail_sheet.dart';

void main() {
  testWidgets('exposes edit for single transactions and invokes the action',
      (tester) async {
    var edited = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showTransactionDetailSheet(
                context: context,
                transaction: _transaction(),
                walletName: 'Cash',
                onEdit: () => edited = true,
                onDelete: () {},
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Transaction'), findsOneWidget);

    await tester.tap(find.text('Edit Transaction'));
    await tester.pumpAndSettle();
    expect(edited, isTrue);
    expect(find.text('Transaction Details'), findsNothing);
  });

  testWidgets('does not expose one-sided edit for transfer legs',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTransactionDetailSheet(
                context: context,
                transaction: _transaction(transferGroupId: 'transfer'),
                walletName: 'Cash',
                onEdit: () {},
                onDelete: () {},
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('Edit Transaction'), findsNothing);
    expect(find.text('Delete Transfer'), findsOneWidget);
  });
}

TransactionModel _transaction({String? transferGroupId}) {
  return TransactionModel(
    id: 'transaction',
    userId: 'user',
    title: 'Lunch',
    amountCentavos: 123,
    type: TransactionType.expense,
    category: 'Food',
    categoryId: 'food',
    walletId: 'wallet',
    date: '2026-01-02',
    timeLabel: '12:00 PM',
    transferGroupId: transferGroupId,
  );
}
