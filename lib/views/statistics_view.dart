import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../data/seed_data.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

enum _StatPeriod { weekly, monthly, annual }

class StatisticsView extends StatefulWidget {
  const StatisticsView({super.key});

  @override
  State<StatisticsView> createState() => _StatisticsViewState();
}

class _StatisticsViewState extends State<StatisticsView> {
  _StatPeriod _period = _StatPeriod.weekly;
  int _selectedWeeklyIdx = 6;
  int _selectedAnnualIdx = 5;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    final addedIncome = finance.userAddedIncomeCentavos;
    final addedExpense = finance.userAddedExpenseCentavos;

    final weeklyIncome =
        SeedData.baselineWeeklyIncomeCentavos + addedIncome;
    final weeklyExpenses =
        SeedData.baselineWeeklyExpensesCentavos + addedExpense;
    final monthlyIncome =
        SeedData.baselineMonthlyIncomeCentavos + addedIncome;
    final monthlyExpenses = finance.totalBudgetSpentCentavos;
    final annualIncome =
        SeedData.baselineAnnualIncomeCentavos + addedIncome;
    final annualExpenses =
        SeedData.baselineAnnualExpensesCentavos + addedExpense;
    final netAnnualSavings = annualIncome - annualExpenses;

    final spentMap = finance.categorySpentMap;
    final totalSpentForPct =
        finance.totalBudgetSpentCentavos > 0
            ? finance.totalBudgetSpentCentavos
            : 1;

    final seedWalletActivity = <String, int>{
      'bdo': 0,
      'gcash': 0,
      'maya': 0,
      'cash': 0,
    };
    for (final tx in finance.transactions) {
      if (!tx.isSeed &&
          tx.type == TransactionType.expense &&
          tx.category != 'Transfer') {
        seedWalletActivity[tx.walletId] =
            (seedWalletActivity[tx.walletId] ?? 0) + tx.amountCentavos;
      }
    }

    final walletRows = ['bdo', 'gcash', 'maya']
        .map((id) {
          final wallet = finance.wallets
              .cast<WalletModel?>()
              .firstWhere((w) => w?.id == id, orElse: () => null);
          if (wallet == null) return null;
          return (
            id: wallet.id,
            name: wallet.name,
            amount: seedWalletActivity[id] ?? 0,
          );
        })
        .whereType<({String id, String name, int amount})>()
        .toList();

    final activeWeeklyBar = SeedData.weeklyBars[_selectedWeeklyIdx];
    final activeAnnualBar = SeedData.annualBars[_selectedAnnualIdx];

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Statistics',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: AppColors.onSurface,
              ),
            ),
            TextButton(
              onPressed: () => nav.navigate(AppRoute.budget),
              child: Text(
                'Budget',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Segmented Period Selector
        Material(
          color: AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Row(
              children: _StatPeriod.values.map((tab) {
                final active = _period == tab;
                final label = switch (tab) {
                  _StatPeriod.weekly => 'Weekly',
                  _StatPeriod.monthly => 'Monthly',
                  _StatPeriod.annual => 'Annual',
                };
                return Expanded(
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: Curves.easeOutCubic,
                    decoration: BoxDecoration(
                      color: active ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () => setState(() => _period = tab),
                        borderRadius: BorderRadius.circular(8),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Center(
                            child: AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 150),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: active
                                    ? AppColors.onPrimary
                                    : AppColors.onSurfaceVariant,
                              ),
                              child: Text(label),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        const SizedBox(height: 20),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            final slide = Tween<Offset>(
              begin: const Offset(0, 0.015),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: slide, child: child),
            );
          },
          child: KeyedSubtree(
            key: ValueKey(_period),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
        if (_period == _StatPeriod.weekly) ...[
          Row(
            children: [
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Weekly Income',
                  value: Formatters.php(weeklyIncome),
                  valueColor: AppColors.positive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Weekly Expenses',
                  value: Formatters.php(weeklyExpenses),
                  valueColor: AppColors.negative,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _BarChartCard(
            title: 'Expense Trends',
            selectedSummary:
                '${activeWeeklyBar.fullLabel}: ${Formatters.php(activeWeeklyBar.amountCentavos, decimals: 0)}',
            bars: SeedData.weeklyBars,
            selectedIndex: _selectedWeeklyIdx,
            onSelectBar: (idx) => setState(() => _selectedWeeklyIdx = idx),
          ),
          const SizedBox(height: 20),
          Text(
            'Wallet Activity',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Material(
            color: AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: AppColors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: List.generate(walletRows.length, (idx) {
                final row = walletRows[idx];
                return Column(
                  children: [
                    ListTile(
                      onTap: () => nav.navigate(
                        AppRoute.walletDetails,
                        walletId: row.id,
                      ),
                      title: Text(
                        row.name,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.onSurface,
                        ),
                      ),
                      trailing: Text(
                        '-${Formatters.php(row.amount)}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.negative,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    if (idx < walletRows.length - 1) const Divider(height: 1),
                  ],
                );
              }),
            ),
          ),
        ] else if (_period == _StatPeriod.monthly) ...[
          Row(
            children: [
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Monthly Income',
                  value: Formatters.php(monthlyIncome),
                  valueColor: AppColors.positive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Monthly Expenses',
                  value: Formatters.php(monthlyExpenses),
                  valueColor: AppColors.negative,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Budget Comparison',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurface,
                      ),
                    ),
                    Text(
                      '${finance.budgetUsagePercent}% of ${Formatters.php(finance.totalBudgetLimitCentavos, decimals: 0)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: 0,
                      end: (finance.budgetUsagePercent / 100).clamp(0.0, 1.0),
                    ),
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value,
                      minHeight: 12,
                      backgroundColor: AppColors.secondaryContainer,
                      color: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Category Breakdown',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.outlineVariant),
            ),
            child: Column(
              children: finance.budgetCategories.map((bc) {
                final amount = spentMap[bc.category] ?? 0;
                final pct = ((amount / totalSpentForPct) * 100).round();
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${bc.category} ($pct%)',
                        style: TextStyle(
                          fontSize: 14,
                          color: AppColors.onSurface,
                        ),
                      ),
                      Text(
                        Formatters.php(amount),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onSurface,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ] else ...[
          Row(
            children: [
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Annual Income',
                  value: Formatters.php(annualIncome, decimals: 0),
                  valueColor: AppColors.positive,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryMetricBox(
                  label: 'Annual Expenses',
                  value: Formatters.php(annualExpenses, decimals: 0),
                  valueColor: AppColors.negative,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _BarChartCard(
            title: 'Monthly Spending (2026)',
            selectedSummary:
                '${activeAnnualBar.fullLabel}: ${Formatters.php(activeAnnualBar.amountCentavos, decimals: 0)}',
            bars: SeedData.annualBars,
            selectedIndex: _selectedAnnualIdx,
            onSelectBar: (idx) => setState(() => _selectedAnnualIdx = idx),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.secondaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Net Annual Savings',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppColors.onSecondaryContainer,
                  ),
                ),
                Text(
                  '+${Formatters.php(netAnnualSavings)}',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _SummaryMetricBox extends StatelessWidget {
  final String label;
  final String value;
  final Color valueColor;

  const _SummaryMetricBox({
    required this.label,
    required this.value,
    required this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: valueColor,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _BarChartCard extends StatelessWidget {
  final String title;
  final String selectedSummary;
  final List<ChartBarPoint> bars;
  final int selectedIndex;
  final ValueChanged<int> onSelectBar;

  const _BarChartCard({
    required this.title,
    required this.selectedSummary,
    required this.bars,
    required this.selectedIndex,
    required this.onSelectBar,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.outlineVariant),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onSurface,
                  ),
                ),
                Text(
                  selectedSummary,
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 128,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: List.generate(bars.length, (idx) {
                  final bar = bars[idx];
                  final selected = idx == selectedIndex;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      child: InkWell(
                        onTap: () => onSelectBar(idx),
                        borderRadius: BorderRadius.circular(6),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: TweenAnimationBuilder<double>(
                                  key: ValueKey('${title}_${bar.shortLabel}'),
                                  tween: Tween(
                                    begin: 0.05,
                                    end: bar.fraction.clamp(0.1, 1.0),
                                  ),
                                  duration: const Duration(milliseconds: 260),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, heightFactor, _) =>
                                      FractionallySizedBox(
                                    heightFactor: heightFactor,
                                    widthFactor: 1,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 150),
                                      decoration: BoxDecoration(
                                        color: (bar.highlight || selected)
                                            ? AppColors.primary
                                            : AppColors.secondary,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                          top: Radius.circular(6),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 6),
                            AnimatedDefaultTextStyle(
                              duration: const Duration(milliseconds: 150),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: (bar.activeText || selected)
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: (bar.activeText || selected)
                                    ? AppColors.primaryAccent
                                    : AppColors.onSurfaceVariant,
                              ),
                              child: Text(bar.shortLabel),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}
