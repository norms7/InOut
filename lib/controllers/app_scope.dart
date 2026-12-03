import 'package:flutter/widgets.dart';

import 'finance_controller.dart';
import 'navigation_controller.dart';

class AppScope extends InheritedNotifier<Listenable> {
  final FinanceController finance;
  final NavigationController navigation;

  const AppScope({
    super.key,
    required this.finance,
    required this.navigation,
    required Listenable super.notifier,
    required super.child,
  });

  static AppScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope found in widget tree');
    return scope!;
  }
}
