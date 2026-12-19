import 'package:flutter/material.dart';

import '../models/wallet_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

enum WalletCardVariant { compact, full, detail }

class WalletCard extends StatelessWidget {
  final WalletModel wallet;
  final WalletCardVariant variant;
  final bool hideBalance;
  final VoidCallback? onTap;

  const WalletCard({
    super.key,
    required this.wallet,
    this.variant = WalletCardVariant.compact,
    this.hideBalance = false,
    this.onTap,
  });

  List<Color> _gradientColors(WalletTheme theme) {
    switch (theme) {
      case WalletTheme.gcash:
        return const [Color(0xFF0057D9), Color(0xFF003E9E)];
      case WalletTheme.maya:
        return const [Color(0xFF0D1F17), Color(0xFF143325)];
      case WalletTheme.bdo:
        return const [Color(0xFF0038A8), Color(0xFF00236E)];
      case WalletTheme.bpi:
        return const [Color(0xFFB11116), Color(0xFF7F0B0F)];
      case WalletTheme.cash:
        return const [Color(0xFFF5F2EB), Color(0xFFEAE4D7)];
      case WalletTheme.unionbank:
        return const [Color(0xFFE86B1A), Color(0xFFB84A0A)];
      case WalletTheme.seabank:
        return const [Color(0xFFFF5A1F), Color(0xFFCC3D0B)];
      case WalletTheme.gotyme:
        return const [Color(0xFF0E7490), Color(0xFF164E63)];
      case WalletTheme.custom:
        return const [Color(0xFF5D1E33), Color(0xFF3E1221)];
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCash = wallet.theme == WalletTheme.cash;
    final fgColor = isCash ? AppLightColors.onSurface : Colors.white;
    final formattedBalance =
        hideBalance
            ? '₱••,•••.••'
            : Formatters.php(wallet.balanceCentavos);

    final decoration = BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: _gradientColors(wallet.theme),
      ),
      borderRadius: BorderRadius.circular(20),
      border: isCash ? Border.all(color: AppColors.cashBorder) : null,
      boxShadow: const [
        BoxShadow(
          color: Color(0x140F172A),
          blurRadius: 8,
          offset: Offset(0, 2),
        ),
      ],
    );

    if (variant == WalletCardVariant.detail) {
      return Container(
        decoration: decoration,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (wallet.theme == WalletTheme.bdo)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 6,
                child: Container(color: AppColors.bdoStripe),
              ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            wallet.theme == WalletTheme.maya
                                ? wallet.name.toLowerCase()
                                : wallet.name,
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w600,
                              color: wallet.theme == WalletTheme.maya
                                  ? AppColors.mayaAccent
                                  : fgColor,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            wallet.accountMask,
                            style: TextStyle(
                              fontFamily: 'JetBrains Mono',
                              fontSize: 12,
                              color: fgColor.withOpacity(0.85),
                            ),
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isCash
                              ? AppLightColors.onSurface.withOpacity(0.08)
                              : Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          wallet.typeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: fgColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Text(
                    'Current Available Balance',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: fgColor.withOpacity(0.8),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formattedBalance,
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w700,
                      color: fgColor,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    if (variant == WalletCardVariant.full) {
      return Container(
        decoration: decoration,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (wallet.theme == WalletTheme.bdo)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 6,
                child: Container(color: AppColors.bdoStripe),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          if (wallet.theme == WalletTheme.gcash) ...[
                            Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.25),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'G',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ] else if (wallet.theme == WalletTheme.bdo ||
                              wallet.theme == WalletTheme.bpi) ...[
                            Container(
                              width: 32,
                              height: 22,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.25),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.3),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                wallet.theme == WalletTheme.maya
                                    ? wallet.name.toLowerCase()
                                    : wallet.name,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: wallet.theme == WalletTheme.maya
                                      ? AppColors.mayaAccent
                                      : fgColor,
                                ),
                              ),
                              Text(
                                wallet.accountMask,
                                style: TextStyle(
                                  fontFamily: isCash ? null : 'JetBrains Mono',
                                  fontSize: 12,
                                  color: fgColor.withOpacity(0.8),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: onTap,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: isCash
                                  ? AppColors.primary
                                  : Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Details',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: isCash ? Colors.white : fgColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isCash ? 'Available Cash' : 'Available Balance',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: fgColor.withOpacity(0.8),
                            ),
                          ),
                          Text(
                            formattedBalance,
                            style: TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              color: fgColor,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Text(
                        wallet.typeLabel,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: fgColor.withOpacity(0.8),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // Compact carousel card
    return MouseRegion(
      cursor: onTap != null ? SystemMouseCursors.click : MouseCursor.defer,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          width: 240,
          height: 144,
          decoration: decoration,
          clipBehavior: Clip.antiAlias,
        child: Stack(
          children: [
            if (wallet.theme == WalletTheme.bdo)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 6,
                child: Container(color: AppColors.bdoStripe),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (wallet.theme == WalletTheme.gcash)
                        Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.25),
                                shape: BoxShape.circle,
                              ),
                              alignment: Alignment.center,
                              child: const Text(
                                'G',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              wallet.shortName,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: fgColor,
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          wallet.theme == WalletTheme.maya
                              ? wallet.shortName.toLowerCase()
                              : wallet.shortName,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: wallet.theme == WalletTheme.maya
                                ? AppColors.mayaAccent
                                : fgColor,
                          ),
                        ),
                      if (wallet.theme == WalletTheme.bdo ||
                          wallet.theme == WalletTheme.bpi)
                        Container(
                          width: 28,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.25),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.3),
                            ),
                          ),
                        )
                      else
                        Text(
                          wallet.compactTypeLabel,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: fgColor.withOpacity(0.8),
                          ),
                        ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formattedBalance,
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: fgColor,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 2),
                      if (wallet.theme == WalletTheme.bdo ||
                          wallet.theme == WalletTheme.bpi)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              wallet.accountMask,
                              style: TextStyle(
                                fontFamily: 'JetBrains Mono',
                                fontSize: 12,
                                color: fgColor.withOpacity(0.85),
                              ),
                            ),
                            Text(
                              wallet.compactTypeLabel,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: fgColor.withOpacity(0.8),
                              ),
                            ),
                          ],
                        )
                      else
                        Text(
                          isCash ? 'On-hand PHP' : wallet.accountMask,
                          style: TextStyle(
                            fontFamily: isCash ? null : 'JetBrains Mono',
                            fontSize: 12,
                            color: fgColor.withOpacity(0.82),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}
