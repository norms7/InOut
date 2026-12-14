import '../models/transaction_model.dart';

class AnalyticsTotals {
  final int incomeCentavos;
  final int expenseCentavos;

  const AnalyticsTotals({
    required this.incomeCentavos,
    required this.expenseCentavos,
  });

  int get netCentavos => incomeCentavos - expenseCentavos;
}

class AnalyticsAggregationService {
  /// Aggregates income and expenses while excluding internal wallet transfers
  /// so moving money between Cash/GCash/BPI never inflates spending totals.
  AnalyticsTotals summarize(Iterable<TransactionModel> transactions) {
    var income = 0;
    var expense = 0;

    for (final tx in transactions) {
      if (tx.deletedAt != null) continue;
      if (tx.transferGroupId != null || tx.category == 'Transfer') {
        continue;
      }
      if (tx.type == TransactionType.income) {
        income += tx.amountCentavos;
      } else {
        expense += tx.amountCentavos;
      }
    }

    return AnalyticsTotals(
      incomeCentavos: income,
      expenseCentavos: expense,
    );
  }
}
