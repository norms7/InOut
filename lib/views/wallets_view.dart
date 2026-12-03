import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';
import '../widgets/add_wallet_sheet.dart';
import '../widgets/wallet_card.dart';

class WalletsView extends StatelessWidget {
  const WalletsView({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Wallets',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                    color: AppColors.onSurface,
                  ),
                ),
                Text(
                  '${finance.wallets.length} connected accounts',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            FilledButton.icon(
              onPressed: () => showAddWalletSheet(context),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text(
                'Add Wallet',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Balance Across Wallets',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Align(
                      key: ValueKey(finance.hideBalance),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        finance.hideBalance
                            ? '₱••,•••.••'
                            : Formatters.php(finance.totalBalance),
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        ...finance.wallets.asMap().entries.map(
          (entry) {
            final idx = entry.key;
            final wallet = entry.value;
            return TweenAnimationBuilder<double>(
              key: ValueKey('wallets_card_${wallet.id}'),
              tween: Tween(begin: 0, end: 1),
              duration: Duration(milliseconds: 240 + (idx * 55).clamp(0, 220)),
              curve: Curves.easeOutCubic,
              builder: (context, value, child) => Opacity(
                opacity: value,
                child: Transform.translate(
                  offset: Offset(0, 12 * (1 - value)),
                  child: child,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: WalletCard(
                  wallet: wallet,
                  variant: WalletCardVariant.full,
                  hideBalance: finance.hideBalance,
                  onTap: () => nav.navigate(
                    AppRoute.walletDetails,
                    walletId: wallet.id,
                  ),
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}
