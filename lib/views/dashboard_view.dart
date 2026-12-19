import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/transaction_detail_sheet.dart';
import '../widgets/transaction_row.dart';
import '../widgets/transfer_sheet.dart';
import '../widgets/wallet_card.dart';

class DashboardView extends StatefulWidget {
  const DashboardView({super.key});

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  bool _showNotificationBanner = false;

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    final recentTransactions = finance.transactions.take(4).toList();
    final remaining = finance.remainingBudgetCentavos;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        // Header
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Material(
                  color: AppColors.primary,
                  shape: const CircleBorder(),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => nav.navigate(AppRoute.profile),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: Center(
                        child: Text(
                          finance.user.initials,
                          style: TextStyle(
                            color: AppColors.onPrimary,
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Good morning!',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      finance.user.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurface,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            Stack(
              children: [
                IconButton(
                  onPressed: () => setState(
                    () => _showNotificationBanner = !_showNotificationBanner,
                  ),
                  icon: const Icon(Icons.notifications_none_rounded, size: 22),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surfaceContainerLow,
                    side: BorderSide(color: AppColors.outlineVariant),
                  ),
                ),
                Positioned(
                  top: 10,
                  right: 11,
                  child: IgnorePointer(
                    child: CircleAvatar(
                      radius: 4,
                      backgroundColor: AppColors.primary,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),

        AnimatedSize(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: _showNotificationBanner
              ? Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            "You've used ${finance.budgetUsagePercent}% of your ${Formatters.php(finance.totalBudgetLimitCentavos, decimals: 0)} monthly budget.",
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.onSecondaryContainer,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => nav.navigate(AppRoute.budget),
                          child: Text(
                            'View',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.primary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        const SizedBox(height: 20),

        // Total Balance Card
        Material(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Total Balance',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.secondary,
                      ),
                    ),
                    InkWell(
                      onTap: finance.toggleHideBalance,
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              finance.hideBalance
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                              size: 16,
                              color: AppColors.secondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              finance.hideBalance ? 'Show' : 'Hide',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppColors.secondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  switchInCurve: Curves.easeOutCubic,
                  child: Align(
                    key: ValueKey(finance.hideBalance),
                    alignment: Alignment.centerLeft,
                    child: Text(
                      finance.hideBalance
                          ? '₱••,•••.••'
                          : Formatters.php(finance.totalBalanceCentavos),
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: AppColors.onPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.only(top: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      top: BorderSide(
                        color: AppColors.onPrimary.withOpacity(0.15),
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '${finance.wallets.length} active wallets',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.secondary,
                        ),
                      ),
                      Expanded(
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: InkWell(
                            onTap: () => nav.navigate(AppRoute.budget),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 2,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      remaining >= 0
                                          ? 'Monthly Budget: ${Formatters.php(remaining, decimals: 0)} left'
                                          : 'Monthly Budget: ${Formatters.php(remaining.abs(), decimals: 0)} over',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.onPrimary,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    size: 16,
                                    color: AppColors.onPrimary,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        const SizedBox(height: 20),

        // Quick Actions
        Row(
          children: [
            Expanded(
              child: _QuickActionTile(
                label: 'Add Money',
                icon: Icons.add_rounded,
                iconBg: AppColors.positiveContainer,
                iconFg: AppColors.positive,
                onTap: () => nav.navigate(
                  AppRoute.addTransaction,
                  txType: TransactionType.income,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionTile(
                label: 'Add Expense',
                icon: Icons.remove_rounded,
                iconBg: AppColors.negativeContainer,
                iconFg: AppColors.negative,
                onTap: () => nav.navigate(
                  AppRoute.addTransaction,
                  txType: TransactionType.expense,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _QuickActionTile(
                label: 'Transfer',
                icon: Icons.swap_horiz_rounded,
                iconBg: AppColors.secondaryContainer,
                iconFg: AppColors.onSecondaryContainer,
                onTap: () => showTransferSheet(context),
              ),
            ),
          ],
        ),

        const SizedBox(height: 24),

        // My Wallets Carousel
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'My Wallets',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            TextButton(
              onPressed: () => nav.navigate(AppRoute.wallets),
              child: Text(
                'Manage',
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
        SizedBox(
          height: 146,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: finance.wallets.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final wallet = finance.wallets[index];
              return RepaintBoundary(
                key: ValueKey('dash_wallet_${wallet.id}'),
                child: WalletCard(
                  wallet: wallet,
                  variant: WalletCardVariant.compact,
                  hideBalance: finance.hideBalance,
                  onTap: () => nav.navigate(
                    AppRoute.walletDetails,
                    walletId: wallet.id,
                  ),
                ),
              );
            },
          ),
        ),

        const SizedBox(height: 24),

        // Recent Transactions
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Recent Transactions',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppColors.onSurface,
              ),
            ),
            TextButton(
              onPressed: () => nav.navigate(AppRoute.transactions),
              child: Text(
                'See All',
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
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: AppColors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: List.generate(recentTransactions.length, (idx) {
              final tx = recentTransactions[idx];
              final wallet = finance.wallets
                  .cast<WalletModel?>()
                  .firstWhere((w) => w?.id == tx.walletId, orElse: () => null);
              return Column(
                key: ValueKey(tx.id),
                children: [
                  TransactionRow(
                    transaction: tx,
                    subtitle:
                        '${wallet?.shortName ?? tx.walletId} • ${Formatters.shortDate(tx.date)}',
                    onTap: () => showTransactionDetailSheet(
                      context: context,
                      transaction: tx,
                      walletName: wallet?.shortName ?? tx.walletId,
                      onEdit: () => nav.navigate(
                        AppRoute.addTransaction,
                        transactionToEdit: tx,
                      ),
                      onDelete: () => finance.deleteTransaction(tx.id),
                    ),
                    onDelete: () => finance.deleteTransaction(tx.id),
                  ),
                  if (idx < recentTransactions.length - 1)
                    const Divider(height: 1),
                ],
              );
            }),
          ),
        ),
      ],
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color iconBg;
  final Color iconFg;
  final VoidCallback onTap;

  const _QuickActionTile({
    required this.label,
    required this.icon,
    required this.iconBg,
    required this.iconFg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration:
                    BoxDecoration(color: iconBg, shape: BoxShape.circle),
                child: Icon(icon, size: 18, color: iconFg),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppColors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
