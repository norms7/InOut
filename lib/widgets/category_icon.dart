import 'package:flutter/material.dart';

import '../models/transaction_model.dart';

class CategoryIcon {
  CategoryIcon._();

  static IconData resolve(String category, TransactionType type) {
    if (type == TransactionType.income || category == 'Income') {
      return Icons.arrow_upward_rounded;
    }

    switch (category) {
      case 'Food':
        return Icons.restaurant_rounded;
      case 'Transportation':
        return Icons.directions_car_rounded;
      case 'Shopping':
        return Icons.shopping_bag_outlined;
      case 'Grocery':
        return Icons.shopping_cart_outlined;
      case 'Transfer':
        return Icons.swap_horiz_rounded;
      case 'Others':
        return Icons.more_horiz_rounded;
      default:
        return Icons.label_outline_rounded;
    }
  }
}
