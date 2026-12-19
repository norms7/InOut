import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inout_finance/main.dart';

void main() {
  testWidgets('unconfigured app does not simulate a successful login',
      (WidgetTester tester) async {
    await tester.pumpWidget(const InOutApp());
    await tester.pump(const Duration(milliseconds: 1800));

    expect(find.text('InOut'), findsOneWidget);
    expect(find.text('Where is my money?'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back!'), findsOneWidget);

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'user@example.com',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'Password123',
    );
    await tester.tap(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Welcome back!'), findsOneWidget);
    expect(find.text('Total Balance'), findsNothing);
    expect(
      find.textContaining('Build InOut with'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
