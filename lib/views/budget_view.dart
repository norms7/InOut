import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../core/money/money.dart';
import '../models/budget_category_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class BudgetView extends StatefulWidget {
  const BudgetView({super.key});

  @override
  State<BudgetView> createState() => _BudgetViewState();
}

class _BudgetViewState extends State<BudgetView> {
  String? _editingCategory;
  final _limitController = TextEditingController();

  bool _addingCategory = false;
  final _newCatNameController = TextEditingController();
  final _newCatLimitController = TextEditingController(text: '3000');
  String? _addError;

  @override
  void dispose() {
    _limitController.dispose();
    _newCatNameController.dispose();
    _newCatLimitController.dispose();
    super.dispose();
  }

  void _startEdit(BudgetCategoryModel cat) {
    setState(() {
      _editingCategory = cat.category;
      _limitController.text = Money.toMajorString(cat.limitCentavos);
    });
  }

  void _saveEdit(String category) {
    final parsedCentavos = Money.tryParseMajorString(_limitController.text);
    if (parsedCentavos != null && parsedCentavos >= 50000) {
      AppScope.of(context)
          .finance
          .updateBudgetLimit(category, parsedCentavos);
    }
    setState(() => _editingCategory = null);
  }

  void _handleAddCategory() {
    final trimmed = _newCatNameController.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _addError = 'Enter a category name.');
      return;
    }
    final limitCentavos =
        Money.tryParseMajorString(_newCatLimitController.text);
    if (limitCentavos == null || limitCentavos < 50000) {
      setState(() => _addError = 'Enter a valid budget of at least ₱500.');
      return;
    }
    final added = AppScope.of(context)
        .finance
        .addExpenseCategory(trimmed, limitCentavos: limitCentavos);
    if (!added) {
      setState(() => _addError = 'That category already exists.');
      return;
    }
    setState(() {
      _addError = null;
      _newCatNameController.clear();
      _newCatLimitController.text = '3000';
      _addingCategory = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    final remaining = finance.remainingBudgetCentavos;
    final usagePct = finance.budgetUsagePercent;
    final spentMap = finance.categorySpentMap;

    final Color badgeBg;
    final Color badgeFg;
    if (usagePct > 100) {
      badgeBg = AppColors.negativeContainer;
      badgeFg = AppColors.onNegativeContainer;
    } else if (usagePct >= 75) {
      badgeBg = AppColors.warningContainer;
      badgeFg = AppColors.onWarningContainer;
    } else {
      badgeBg = AppColors.positiveContainer;
      badgeFg = AppColors.onPositiveContainer;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        // Contextual Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => nav.navigate(AppRoute.dashboard),
              icon: const Icon(Icons.chevron_left_rounded),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceContainerLow,
                side: BorderSide(color: AppColors.outlineVariant),
              ),
            ),
            Text(
              'Monthly Budget',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            Text(
              'Dec 2026',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Budget Summary Card
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Remaining Budget',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        remaining < 0
                            ? '-${Formatters.php(remaining.abs())}'
                            : Formatters.php(remaining),
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.5,
                          color: remaining < 0
                              ? AppColors.negative
                              : AppColors.onSurface,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$usagePct% Used',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(
                    begin: 0,
                    end: (usagePct / 100).clamp(0.0, 1.0),
                  ),
                  duration: const Duration(milliseconds: 280),
                  curve: Curves.easeOutCubic,
                  builder: (context, value, _) => LinearProgressIndicator(
                    value: value,
                    minHeight: 12,
                    backgroundColor: AppColors.secondaryContainer,
                    color:
                        usagePct > 100 ? AppColors.negative : AppColors.primary,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Spent: ${Formatters.php(finance.totalBudgetSpentCentavos)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Text(
                    'Budget: ${Formatters.php(finance.totalBudgetLimitCentavos)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSurfaceVariant,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        // Expense Breakdown Header + Add Category Button
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Expense Breakdown',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            FilledButton.icon(
              onPressed: () {
                setState(() {
                  _addingCategory = !_addingCategory;
                  _addError = null;
                });
              },
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add Category'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _addingCategory
              ? Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryContainer.withOpacity(0.65),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'New Expense Category',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primary,
                              ),
                            ),
                            IconButton(
                              onPressed: () =>
                                  setState(() => _addingCategory = false),
                              icon: const Icon(Icons.close_rounded, size: 16),
                              style: IconButton.styleFrom(
                                backgroundColor: AppColors.surface,
                                minimumSize: const Size(28, 28),
                                padding: EdgeInsets.zero,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _newCatNameController,
                          decoration: const InputDecoration(
                            hintText: 'Category name (e.g., Bills)',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _newCatLimitController,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'Monthly limit (₱)',
                          ),
                        ),
                        if (_addError != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            _addError!,
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.negative,
                            ),
                          ),
                        ],
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: _handleAddCategory,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text(
                              'Save Category',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        // Category Cards
        ...finance.budgetCategories.map((bc) {
          final spent = spentMap[bc.category] ?? bc.baselineSpentCentavos;
          final pct = bc.limitCentavos > 0
              ? ((spent / bc.limitCentavos) * 100).round()
              : 0;
          final isOver = spent > bc.limitCentavos;
          final isNear = !isOver && pct >= 85;
          final barColor = isOver
              ? AppColors.negative
              : isNear
                  ? AppColors.warning
                  : (bc.category == 'Others'
                      ? AppColors.secondary
                      : AppColors.primary);

          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
              color: AppColors.surfaceContainerLow,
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
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                bc.category,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.onSurface,
                                ),
                              ),
                              if (isOver)
                                _StatusChip(
                                  label: 'Over Budget',
                                  bg: AppColors.negativeContainer,
                                  fg: AppColors.onNegativeContainer,
                                ),
                              if (isNear)
                                _StatusChip(
                                  label: 'Near Limit',
                                  bg: AppColors.warningContainer,
                                  fg: AppColors.onWarningContainer,
                                ),
                            ],
                          ),
                        ),
                        if (_editingCategory == bc.category) ...[
                          SizedBox(
                            width: 84,
                            child: TextField(
                              controller: _limitController,
                              keyboardType: TextInputType.number,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                              decoration: const InputDecoration(
                                contentPadding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          FilledButton(
                            onPressed: () => _saveEdit(bc.category),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                            ),
                            child: const Text(
                              'Save',
                              style: TextStyle(fontSize: 11),
                            ),
                          ),
                        ] else ...[
                          InkWell(
                            onTap: () => _startEdit(bc),
                            borderRadius: BorderRadius.circular(6),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    '${Formatters.php(spent, decimals: 0)} / ${Formatters.php(bc.limitCentavos, decimals: 0)}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                      color: isOver
                                          ? AppColors.negative
                                          : AppColors.onSurface,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 13,
                                    color: AppColors.outline,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                        if (finance.budgetCategories.length > 1)
                          IconButton(
                            onPressed: () =>
                                finance.deleteExpenseCategory(bc.category),
                            tooltip: 'Delete ${bc.category}',
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                            ),
                            color: AppColors.outline,
                            style: IconButton.styleFrom(
                              minimumSize: const Size(30, 30),
                              padding: EdgeInsets.zero,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(
                          begin: 0,
                          end: (pct / 100).clamp(0.0, 1.0),
                        ),
                        duration: const Duration(milliseconds: 280),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 8,
                          backgroundColor: AppColors.surfaceContainerHigh,
                          color: barColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;

  const _StatusChip({
    required this.label,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: fg),
      ),
    );
  }
}
