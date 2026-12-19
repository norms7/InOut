import 'package:flutter/foundation.dart';

import '../models/transaction_model.dart';

enum AppRoute {
  splash,
  login,
  dashboard,
  wallets,
  walletDetails,
  addTransaction,
  transactions,
  budget,
  statistics,
  profile,
}

class NavigationController extends ChangeNotifier {
  AppRoute _currentRoute = AppRoute.splash;
  String _selectedWalletId = 'gcash';
  TransactionType _addTxInitialType = TransactionType.expense;
  String _addTxInitialWalletId = 'gcash';
  TransactionModel? _transactionToEdit;

  AppRoute get currentRoute => _currentRoute;
  String get selectedWalletId => _selectedWalletId;
  TransactionType get addTxInitialType => _addTxInitialType;
  String get addTxInitialWalletId => _addTxInitialWalletId;
  TransactionModel? get transactionToEdit => _transactionToEdit;

  int get activeTabIndex {
    switch (_currentRoute) {
      case AppRoute.dashboard:
        return 0;
      case AppRoute.wallets:
      case AppRoute.walletDetails:
        return 1;
      case AppRoute.transactions:
      case AppRoute.addTransaction:
        return 2;
      case AppRoute.statistics:
        return 3;
      case AppRoute.budget:
        return 4;
      case AppRoute.profile:
        return -1;
      case AppRoute.splash:
      case AppRoute.login:
        return 0;
    }
  }

  void navigate(
    AppRoute route, {
    String? walletId,
    TransactionType? txType,
    TransactionModel? transactionToEdit,
  }) {
    if (walletId != null) {
      _selectedWalletId = walletId;
      _addTxInitialWalletId = walletId;
    }
    if (txType != null) {
      _addTxInitialType = txType;
    }
    if (route == AppRoute.addTransaction) {
      _transactionToEdit = transactionToEdit;
      if (transactionToEdit != null) {
        _addTxInitialWalletId = transactionToEdit.walletId;
        _addTxInitialType = transactionToEdit.type;
      }
    } else {
      _transactionToEdit = null;
    }
    _currentRoute = route;
    notifyListeners();
  }

  void selectBottomTab(int index) {
    switch (index) {
      case 0:
        navigate(AppRoute.dashboard);
        break;
      case 1:
        navigate(AppRoute.wallets);
        break;
      case 2:
        navigate(AppRoute.transactions);
        break;
      case 3:
        navigate(AppRoute.statistics);
        break;
      case 4:
        navigate(AppRoute.budget);
        break;
    }
  }
}
