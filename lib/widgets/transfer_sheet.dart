import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../core/money/money.dart';
import '../theme/app_theme.dart';
import '../utils/formatters.dart';

Future<void> showTransferSheet(BuildContext context) {
  final finance = AppScope.of(context).finance;
  final wallets = finance.wallets;
  if (wallets.length < 2) return Future.value();

  String fromId = wallets.length > 3 ? wallets[3].id : wallets.first.id;
  String toId = wallets.first.id;
  if (fromId == toId) toId = wallets[1].id;

  final amountController = TextEditingController(text: '1500');
  final noteController = TextEditingController();
  String? errorMessage;

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (context, setModalState) {
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.secondaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.swap_horiz_rounded,
                            size: 18,
                            color: AppColors.onSecondaryContainer,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Transfer Between Wallets',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                            color: AppColors.onSurface,
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      icon: const Icon(Icons.close_rounded, size: 18),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.surfaceContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: fromId,
                        decoration: const InputDecoration(labelText: 'From'),
                        items: wallets
                            .map(
                              (w) => DropdownMenuItem(
                                value: w.id,
                                child: Text(
                                  '${w.shortName} (${Formatters.php(w.balanceCentavos, decimals: 0)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setModalState(() => fromId = val);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: toId,
                        decoration: const InputDecoration(labelText: 'To'),
                        items: wallets
                            .map(
                              (w) => DropdownMenuItem(
                                value: w.id,
                                child: Text(
                                  '${w.shortName} (${Formatters.php(w.balanceCentavos, decimals: 0)})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) setModalState(() => toId = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Amount',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'e.g., Cash-in for weekly bills',
                  ),
                ),
                if (errorMessage != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.negativeContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      errorMessage!,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.onNegativeContainer,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    final parsedCentavos =
                        Money.tryParseMajorString(amountController.text);
                    if (fromId == toId) {
                      setModalState(
                        () => errorMessage = 'Please choose two different wallets.',
                      );
                      return;
                    }
                    if (parsedCentavos == null || parsedCentavos <= 0) {
                      setModalState(
                        () => errorMessage = 'Enter a valid amount greater than ₱0.',
                      );
                      return;
                    }
                    final ok = finance.transferFunds(
                      fromId: fromId,
                      toId: toId,
                      amountCentavos: parsedCentavos,
                      note: noteController.text,
                    );
                    if (!ok) {
                      setModalState(
                        () => errorMessage = 'Insufficient balance in source wallet.',
                      );
                      return;
                    }
                    Navigator.of(ctx).pop();
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: AppColors.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Confirm Transfer',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          );
        },
      );
    },
  );
}
