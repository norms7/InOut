import 'package:flutter/material.dart';

import '../models/transaction_conflict_model.dart';
import '../models/transaction_model.dart';
import '../models/wallet_model.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

class TransactionConflictCard extends StatelessWidget {
  final TransactionConflictModel conflict;
  final List<WalletModel> wallets;
  final bool resolving;
  final VoidCallback onKeepLocal;
  final VoidCallback onUseRemote;

  const TransactionConflictCard({
    super.key,
    required this.conflict,
    required this.wallets,
    required this.resolving,
    required this.onKeepLocal,
    required this.onUseRemote,
  });

  String _walletName(String walletId) {
    for (final wallet in wallets) {
      if (wallet.id == walletId) return wallet.name;
    }
    return 'Unavailable wallet';
  }

  String _versionSummary(
    TransactionModel? transaction, {
    required String missingText,
  }) {
    if (transaction == null) return missingText;
    final type = transaction.deletedAt != null
        ? 'Deleted'
        : transaction.type == TransactionType.income
            ? 'Income'
            : 'Expense';
    return '${transaction.title}\n'
        '$type • ${Formatters.php(transaction.amountCentavos)}\n'
        '${_walletName(transaction.walletId)} • ${transaction.date}';
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppColors.surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Transaction changed on another device',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.onSurface,
              ),
            ),
            const SizedBox(height: 12),
            _ConflictVersion(
              title: 'This device',
              summary: _versionSummary(
                conflict.localTransaction,
                missingText: 'Local transaction unavailable.',
              ),
            ),
            const SizedBox(height: 8),
            _ConflictVersion(
              title: 'Latest server version',
              summary: _versionSummary(
                conflict.remoteTransaction,
                missingText: 'No server transaction exists.',
              ),
            ),
            if (!conflict.canResolve) ...[
              const SizedBox(height: 10),
              Text(
                conflict.hasLinkedTransfer
                    ? 'This linked transfer is preserved and cannot be resolved one leg at a time.'
                    : 'This conflict is missing its local transaction, so no changes can be made.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton(
                    onPressed: resolving ? null : onKeepLocal,
                    child: const Text('Keep this version'),
                  ),
                  FilledButton(
                    onPressed: resolving ? null : onUseRemote,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.onPrimary,
                    ),
                    child: const Text('Use server version'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ConflictVersion extends StatelessWidget {
  final String title;
  final String summary;

  const _ConflictVersion({
    required this.title,
    required this.summary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            summary,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              color: AppColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
