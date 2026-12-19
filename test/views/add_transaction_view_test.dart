import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/controllers/app_scope.dart';
import 'package:inout_finance/controllers/finance_controller.dart';
import 'package:inout_finance/controllers/navigation_controller.dart';
import 'package:inout_finance/models/transaction_model.dart';
import 'package:inout_finance/models/wallet_model.dart';
import 'package:inout_finance/views/add_transaction_view.dart';

void main() {
  testWidgets('loads and saves an existing transaction as an edit',
      (tester) async {
    final finance = FinanceController();
    addTearDown(finance.dispose);
    final navigation = NavigationController();
    addTearDown(navigation.dispose);
    final wallet = finance.addWallet(
      name: 'Cash',
      shortName: 'Cash',
      accountMask: 'Physical PHP',
      typeLabel: 'On Hand',
      compactTypeLabel: 'Physical',
      balanceCentavos: 10000,
      theme: WalletTheme.cash,
    );
    final transaction = finance.addTransaction(
      title: 'Lunch',
      amountCentavos: 123,
      type: TransactionType.expense,
      category: 'Food',
      walletId: wallet.id,
      date: '2026-01-02',
    );
    navigation.navigate(
      AppRoute.addTransaction,
      transactionToEdit: transaction,
    );
    final notifier = Listenable.merge([finance, navigation]);

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          finance: finance,
          navigation: navigation,
          notifier: notifier,
          child: const AddTransactionView(),
        ),
      ),
    );

    expect(find.text('Edit Transaction'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
    await tester.enterText(find.byType(TextField).at(0), '4.56');
    await tester.enterText(find.byType(TextField).at(1), 'Updated lunch');
    await tester.drag(find.byType(ListView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsOneWidget);
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();

    expect(finance.transactions.single.title, 'Updated lunch');
    expect(finance.transactions.single.amountCentavos, 456);
    expect(finance.wallets.single.balanceCentavos, 9544);
    expect(find.text('Transaction updated to Cash.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
