import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../core/money/money.dart';
import '../models/wallet_model.dart';
import '../theme/app_theme.dart';

class _WalletPreset {
  final String label;
  final String name;
  final String typeLabel;
  final String compactTypeLabel;
  final WalletTheme theme;

  const _WalletPreset({
    required this.label,
    required this.name,
    required this.typeLabel,
    required this.compactTypeLabel,
    required this.theme,
  });
}

const List<_WalletPreset> _presets = [
  _WalletPreset(
    label: 'UnionBank',
    name: 'UnionBank',
    typeLabel: 'ATM / Debit',
    compactTypeLabel: 'Debit',
    theme: WalletTheme.unionbank,
  ),
  _WalletPreset(
    label: 'SeaBank',
    name: 'SeaBank',
    typeLabel: 'Digital Bank',
    compactTypeLabel: 'Digital',
    theme: WalletTheme.seabank,
  ),
  _WalletPreset(
    label: 'GoTyme',
    name: 'GoTyme Bank',
    typeLabel: 'Digital Bank',
    compactTypeLabel: 'Digital',
    theme: WalletTheme.gotyme,
  ),
  _WalletPreset(
    label: 'Custom',
    name: '',
    typeLabel: 'Digital Wallet',
    compactTypeLabel: 'Wallet',
    theme: WalletTheme.custom,
  ),
];

Future<void> showAddWalletSheet(BuildContext context) {
  final finance = AppScope.of(context).finance;

  var selectedPreset = 0;
  final nameController = TextEditingController(text: 'UnionBank');
  final digitsController = TextEditingController(text: '6192');
  final balanceController = TextEditingController(text: '5000');
  var typeLabel = 'ATM / Debit';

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
                    Text(
                      'Connect New Wallet',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurface,
                      ),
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
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'Connect UnionBank, SeaBank, GoTyme, or another custom wallet.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.onSecondaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: List.generate(_presets.length, (idx) {
                    final preset = _presets[idx];
                    final active = idx == selectedPreset;
                    return Expanded(
                      child: Padding(
                        padding: EdgeInsets.only(
                          right: idx < _presets.length - 1 ? 6 : 0,
                        ),
                        child: OutlinedButton(
                          onPressed: () {
                            setModalState(() {
                              selectedPreset = idx;
                              nameController.text = preset.name;
                              typeLabel = preset.typeLabel;
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: active
                                ? AppColors.primaryContainer
                                : AppColors.surface,
                            foregroundColor: active
                                ? AppColors.primary
                                : AppColors.onSurfaceVariant,
                            side: BorderSide(
                              color: active
                                  ? AppColors.primary
                                  : AppColors.outlineVariant,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          child: Text(
                            preset.label,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Wallet Name'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: digitsController,
                        maxLength: 4,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Last 4 Digits',
                          counterText: '',
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: typeLabel,
                        decoration: const InputDecoration(
                          labelText: 'Account Type',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'Digital Wallet',
                            child: Text('Digital Wallet'),
                          ),
                          DropdownMenuItem(
                            value: 'Digital Bank',
                            child: Text('Digital Bank'),
                          ),
                          DropdownMenuItem(
                            value: 'ATM / Debit',
                            child: Text('ATM / Debit'),
                          ),
                          DropdownMenuItem(
                            value: 'On Hand',
                            child: Text('On Hand'),
                          ),
                        ],
                        onChanged: (val) {
                          if (val != null) setModalState(() => typeLabel = val);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: balanceController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Opening Balance',
                    prefixText: '₱ ',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () {
                    final name = nameController.text.trim();
                    if (name.isEmpty) return;
                    final balanceCentavos =
                        Money.tryParseMajorString(balanceController.text);
                    if (balanceCentavos == null || balanceCentavos < 0) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        const SnackBar(
                          content: Text('Enter a valid non-negative balance.'),
                        ),
                      );
                      return;
                    }
                    final digits = digitsController.text
                        .replaceAll(RegExp(r'\D'), '');
                    final preset = _presets[selectedPreset];
                    finance.addWallet(
                      name: name,
                      shortName: name.split(' ').first,
                      accountMask: typeLabel == 'On Hand'
                          ? 'Physical PHP'
                          : '•••• ${digits.isEmpty ? '1024' : digits}',
                      typeLabel: typeLabel,
                      compactTypeLabel: preset.compactTypeLabel,
                      balanceCentavos: balanceCentavos,
                      theme: preset.theme,
                    );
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
                    'Add Wallet',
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
