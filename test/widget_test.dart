import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/main.dart';

void main() {
  testWidgets('InOut app flow smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const InOutApp());
    await tester.pumpAndSettle();

    expect(find.text('InOut'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back!'), findsOneWidget);

    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Total Balance'), findsOneWidget);
    expect(find.text('My Wallets'), findsOneWidget);
    expect(find.text('Cash'), findsOneWidget);

    await tester.tap(find.text('Budget'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly Budget'), findsOneWidget);
  });
}
