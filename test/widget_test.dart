import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/main.dart';

void main() {
  testWidgets('InOut app flow smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const InOutApp());
    await tester.pump(const Duration(milliseconds: 1800));

    expect(find.text('InOut'), findsOneWidget);
    expect(find.text('Where is my money?'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back!'), findsOneWidget);

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Total Balance'), findsOneWidget);
    expect(find.text('My Wallets'), findsOneWidget);
    expect(find.text('0 active wallets'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly Budget'), findsOneWidget);
  });
}
