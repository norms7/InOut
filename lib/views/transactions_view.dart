import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_row.dart';

class TransactionsView extends StatefulWidget {
  const TransactionsView({super.key});

  @override
  State<TransactionsView> createState() => _TransactionsViewState();
}

class _TransactionsViewState extends State<TransactionsView> {
  final _searchController = TextEditingController();
  String _search = '';
  String _filterWallet = 'all';
  String _filterCategory = 'all';
  String _filterType = 'all';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() {
      _search = '';
      _filterWallet = 'all';
      _filterCategory = 'all';
      _filterType = 'all';
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    final categoryOptions = <String>{
      ...finance.budgetCategories.map((b) => b.category),
      'Income',
      'Transfer',
    }.toList();

    final selectedCategory = (_filterCategory == 'all' ||
            categoryOptions.contains(_filterCategory))
        ? _filterCategory
        : 'all';

    final query = _search.trim().toLowerCase();
    final filtered = finance.transactions.where((tx) {
      final matchQuery = query.isEmpty ||
          tx.title.toLowerCase().contains(query) ||
          (tx.notes?.toLowerCase().contains(query) ?? false);
      final matchWallet =
          _filterWallet == 'all' || tx.walletId == _filterWallet;
      final matchCategory =
          selectedCategory == 'all' || tx.category == selectedCategory;
      final matchType = _filterType == 'all' ||
          (_filterType == 'expense' && tx.type == TransactionType.expense) ||
          (_filterType == 'income' && tx.type == TransactionType.income);
      return matchQuery && matchWallet && matchCategory && matchType;
    }).toList();

    final groupedMap = <String, List<TransactionModel>>{};
    for (final tx in filtered) {
      groupedMap.putIfAbsent(tx.date, () => []).add(tx);
    }
    final sortedDates = groupedMap.keys.toList()
      ..sort((a, b) => b.compareTo(a));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Transactions',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.4,
                color: AppColors.onSurface,
              ),
            ),
            IconButton(
              onPressed: () => nav.navigate(
                AppRoute.addTransaction,
                txType: TransactionType.expense,
              ),
              tooltip: 'Add Transaction',
              icon: const Icon(Icons.add_rounded, size: 18),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Search
        TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _search = val),
          decoration: InputDecoration(
            hintText: 'Search merchant or note...',
            prefixIcon: Icon(Icons.search_rounded, color: AppColors.outline),
            fillColor: AppColors.surfaceContainerLow,
          ),
        ),
        const SizedBox(height: 10),

        // Filter Dropdowns
        Row(
          children: [
            Expanded(
              child: _FilterDropdown(
                value: _filterWallet,
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('All Wallets'),
                  ),
                  ...finance.wallets.map(
                    (w) => DropdownMenuItem(
                      value: w.id,
                      child: Text(w.shortName),
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _filterWallet = val);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _FilterDropdown(
                value: selectedCategory,
                items: [
                  const DropdownMenuItem(
                    value: 'all',
                    child: Text('All Categories'),
                  ),
                  ...categoryOptions.map(
                    (cat) => DropdownMenuItem(
                      value: cat,
                      child: Text(cat == 'Transportation' ? 'Transit' : cat),
                    ),
                  ),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _filterCategory = val);
                },
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _FilterDropdown(
                value: _filterType,
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('All Types')),
                  DropdownMenuItem(value: 'expense', child: Text('Expense')),
                  DropdownMenuItem(value: 'income', child: Text('Income')),
                ],
                onChanged: (val) {
                  if (val != null) setState(() => _filterType = val);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),

        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            switchInCurve: Curves.easeOutCubic,
            child: sortedDates.isEmpty
                ? Container(
                    key: const ValueKey('tx_empty'),
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.outlineVariant),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'No matching transactions',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppColors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Try adjusting your search or filter selections.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 14),
                        FilledButton(
                          onPressed: _resetFilters,
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.onPrimary,
                          ),
                          child: const Text('Reset Filters'),
                        ),
                      ],
                    ),
                  )
                : Column(
                    key: ValueKey('tx_groups_${sortedDates.length}_${filtered.length}'),
                    children: sortedDates.map((dateKey) {
                      final items = groupedMap[dateKey]!;
                      return Padding(
                        key: ValueKey('group_$dateKey'),
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              Formatters.groupHeading(dateKey),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Material(
                              color: AppColors.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: AppColors.outlineVariant,
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: List.generate(items.length, (idx) {
                                  final tx = items[idx];
                                  final wallet = finance.wallets
                                      .cast<WalletModel?>()
                                      .firstWhere(
                                        (w) => w?.id == tx.walletId,
                                        orElse: () => null,
                                      );
                                  final walletLabel =
                                      wallet?.shortName ?? tx.walletId;
                                  return Column(
                                    key: ValueKey(tx.id),
                                    children: [
                                      TransactionRow(
                                        transaction: tx,
                                        subtitle:
                                            '$walletLabel • ${tx.category}',
                                        hideBalance: finance.hideBalance,
                                        onTap: () => showTransactionDetailSheet(
                                          context: context,
                                          transaction: tx,
                                          walletName: walletLabel,
                                          onDelete: () =>
                                              finance.deleteTransaction(tx.id),
                                        ),
                                        onDelete: () =>
                                            finance.deleteTransaction(tx.id),
                                      ),
                                      if (idx < items.length - 1)
                                        const Divider(height: 1),
                                    ],
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
        ),
      ],
    );
  }
}

class _FilterDropdown extends StatelessWidget {
  final String value;
  final List<DropdownMenuItem<String>> items;
  final ValueChanged<String?> onChanged;

  const _FilterDropdown({
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      value: value,
      isExpanded: true,
      iconSize: 18,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: AppColors.onSurface,
      ),
      decoration: const InputDecoration(
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      items: items,
      onChanged: onChanged,
    );
  }
}
