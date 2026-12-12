import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../theme/app_theme.dart';
import 'budget_view.dart';
import 'dashboard_view.dart';
import 'profile_view.dart';
import 'statistics_view.dart';
import 'transactions_view.dart';
import 'wallet_details_view.dart';
import 'wallets_view.dart';

class MainShellView extends StatelessWidget {
  const MainShellView({super.key});

  @override
  Widget build(BuildContext context) {
    final nav = AppScope.of(context).navigation;
    final activeTab = nav.activeTabIndex;

    final Widget body = KeyedSubtree(
      key: ValueKey(
        nav.currentRoute == AppRoute.walletDetails
            ? '${nav.currentRoute}_${nav.selectedWalletId}'
            : nav.currentRoute,
      ),
      child: switch (nav.currentRoute) {
        AppRoute.dashboard => const DashboardView(),
        AppRoute.wallets => const WalletsView(),
        AppRoute.walletDetails => const WalletDetailsView(),
        AppRoute.transactions => const TransactionsView(),
        AppRoute.budget => const BudgetView(),
        AppRoute.statistics => const StatisticsView(),
        AppRoute.profile => const ProfileView(),
        AppRoute.splash || AppRoute.login || AppRoute.addTransaction =>
          const DashboardView(),
      },
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: AnimatedSwitcher(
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
              child: body,
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 508),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x140F172A),
                      blurRadius: 16,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: BorderSide(color: AppColors.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SizedBox(
                    height: 64,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        children: [
                    _NavTabItem(
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home_rounded,
                      label: 'Home',
                      selected: activeTab == 0,
                      onTap: () => nav.selectBottomTab(0),
                    ),
                    _NavTabItem(
                      icon: Icons.account_balance_wallet_outlined,
                      activeIcon: Icons.account_balance_wallet_rounded,
                      label: 'Wallets',
                      selected: activeTab == 1,
                      onTap: () => nav.selectBottomTab(1),
                    ),
                    _NavTabItem(
                      icon: Icons.list_alt_rounded,
                      activeIcon: Icons.list_alt_rounded,
                      label: 'Transactions',
                      selected: activeTab == 2,
                      onTap: () => nav.selectBottomTab(2),
                    ),
                    _NavTabItem(
                      icon: Icons.bar_chart_rounded,
                      activeIcon: Icons.bar_chart_rounded,
                      label: 'Statistics',
                      selected: activeTab == 3,
                      onTap: () => nav.selectBottomTab(3),
                    ),
                    _NavTabItem(
                      icon: Icons.savings_outlined,
                      activeIcon: Icons.savings_rounded,
                      label: 'Budget',
                      selected: activeTab == 4,
                      onTap: () => nav.selectBottomTab(4),
                    ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavTabItem extends StatelessWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _NavTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.primary : AppColors.onSurfaceVariant;
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOutCubic,
        margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? AppColors.primaryContainer.withOpacity(0.55)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                AnimatedScale(
                  scale: selected ? 1.06 : 1.0,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: Icon(
                    selected ? activeIcon : icon,
                    size: 21,
                    color: color,
                  ),
                ),
                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 150),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: color,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
