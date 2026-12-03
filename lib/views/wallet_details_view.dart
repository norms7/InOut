import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../models/transaction_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_row.dart';
import '../widgets/wallet_card.dart';

class WalletDetailsView extends StatelessWidget {
  const WalletDetailsView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    final wallet = finance.wallets.firstWhere(
      (w) => w.id == nav.selectedWalletId,
      orElse: () => finance.wallets.first,
    );

    final walletTxs =
        finance.transactions.where((t) => t.walletId == wallet.id).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: () => nav.navigate(AppRoute.wallets),
              icon: const Icon(Icons.chevron_left_rounded),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surfaceContainerLow,
                side: BorderSide(color: AppColors.outlineVariant),
              ),
            ),
            Text(
              '${wallet.name} Details',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            IconButton(
              onPressed: () => nav.navigate(
                AppRoute.addTransaction,
                walletId: wallet.id,
                txType: TransactionType.expense,
              ),
              icon: const Icon(Icons.add_rounded, size: 18),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 280),
          curve: Curves.easeOutCubic,
          builder: (context, value, child) => Opacity(
            opacity: value,
            child: Transform.scale(scale: 0.97 + 0.03 * value, child: child),
          ),
          child: WalletCard(
            wallet: wallet,
            variant: WalletCardVariant.detail,
            hideBalance: finance.hideBalance,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: _FlowMetricCard(
                label: 'Total Received',
                amount: finance.hideBalance
                    ? '₱••,•••.••'
                    : Formatters.php(wallet.totalReceived),
                icon: Icons.arrow_upward_rounded,
                color: AppColors.positive,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _FlowMetricCard(
                label: 'Total Spent',
                amount: finance.hideBalance
                    ? '₱••,•••.••'
                    : Formatters.php(wallet.totalSpent),
                icon: Icons.arrow_downward_rounded,
                color: AppColors.negative,
              ),
            ),
          ],
        ),
        const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Wallet History',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            TextButton(
              onPressed: () => nav.navigate(AppRoute.transactions),
              child: Text(
                'All Transactions',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.primary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: walletTxs.isEmpty
              ? Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.outlineVariant),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'No transactions recorded for ${wallet.name} yet.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                )
              : Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: AppColors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: List.generate(walletTxs.length, (idx) {
                      final tx = walletTxs[idx];
                      return Column(
                        key: ValueKey(tx.id),
                        children: [
                          TransactionRow(
                            transaction: tx,
                            subtitle:
                                '${tx.category} • ${Formatters.fullDate(tx.date)}',
                            hideBalance: finance.hideBalance,
                            onTap: () => showTransactionDetailSheet(
                              context: context,
                              transaction: tx,
                              walletName: wallet.shortName,
                              onDelete: () => finance.deleteTransaction(tx.id),
                            ),
                            onDelete: () => finance.deleteTransaction(tx.id),
                          ),
                          if (idx < walletTxs.length - 1)
                            const Divider(height: 1),
                        ],
                      );
                    }),
                  ),
                ),
        ),
      ],
    );
  }
}

class _FlowMetricCard extends StatelessWidget {
  final String label;
  final String amount;
  final IconData icon;
  final Color color;

  const _FlowMetricCard({
    required this.label,
    required this.amount,
    required this.icon,
    required this.color,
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
          Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            amount,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w600,
              color: AppColors.onSurface,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
