import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../core/errors/app_exception.dart';
import '../core/money/money.dart';
import '../models/transaction_model.dart';
import '../theme/app_theme.dart';
import '../widgets/category_icon.dart';

class AddTransactionView extends StatefulWidget {
  const AddTransactionView({super.key});

  @override
  State<AddTransactionView> createState() => _AddTransactionViewState();
}

class _AddTransactionViewState extends State<AddTransactionView> {
  late TransactionType _txType;
  late TextEditingController _amountController;
  late TextEditingController _descriptionController;
  final _notesController = TextEditingController();
  final _newCategoryController = TextEditingController();

  String _selectedCategory = 'Food';
  String _selectedWalletId = 'gcash';
  String _selectedDate = '2026-12-03';
  bool _initialized = false;
  bool _showNewCatInput = false;
  bool _isSaving = false;
  String? _savedWalletName;
  TransactionModel? _editingTransaction;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final scope = AppScope.of(context);
    _editingTransaction = scope.navigation.transactionToEdit;
    final editing = _editingTransaction;
    if (editing != null) {
      _txType = editing.type;
      _selectedWalletId = editing.walletId;
      _selectedCategory = editing.category;
      _selectedDate = editing.date;
      _amountController = TextEditingController(
          text: Money.toMajorString(editing.amountCentavos));
      _descriptionController = TextEditingController(text: editing.title);
      _notesController.text = editing.notes ?? '';
      _initialized = true;
      return;
    }
    _txType = scope.navigation.addTxInitialType;
    _selectedWalletId = scope.navigation.addTxInitialWalletId;
    if (_txType == TransactionType.income) {
      _selectedCategory = 'Income';
      _amountController = TextEditingController(text: '5000.00');
      _descriptionController = TextEditingController(
        text: 'Client Project Deposit',
      );
    } else {
      _selectedCategory = scope.finance.budgetCategories.isNotEmpty
          ? scope.finance.budgetCategories.first.category
          : 'Food';
      _amountController = TextEditingController(text: '245.00');
      _descriptionController =
          TextEditingController(text: 'Jollibee Bonifacio');
    }
    _initialized = true;
  }

  @override
  void dispose() {
    _amountController.dispose();
    _descriptionController.dispose();
    _notesController.dispose();
    _newCategoryController.dispose();
    super.dispose();
  }

  void _switchType(TransactionType next) {
    final finance = AppScope.of(context).finance;
    setState(() {
      _txType = next;
      _savedWalletName = null;
      _showNewCatInput = false;
      if (next == TransactionType.income) {
        _selectedCategory = 'Income';
        if (_descriptionController.text == 'Jollibee Bonifacio') {
          _descriptionController.text = 'Client Project Deposit';
          _amountController.text = '5000.00';
        }
      } else {
        _selectedCategory = finance.budgetCategories.isNotEmpty
            ? finance.budgetCategories.first.category
            : 'Food';
        if (_descriptionController.text == 'Client Project Deposit') {
          _descriptionController.text = 'Jollibee Bonifacio';
          _amountController.text = '245.00';
        }
      }
    });
  }

  void _handleAddCategory() {
    final name = _newCategoryController.text.trim();
    if (name.isEmpty) return;
    AppScope.of(context).finance.addExpenseCategory(name);
    setState(() {
      _selectedCategory = name;
      _newCategoryController.clear();
      _showNewCatInput = false;
    });
  }

  Future<void> _handleSave() async {
    final finance = AppScope.of(context).finance;
    final amountCentavos = Money.tryParseMajorString(_amountController.text);
    final title = _descriptionController.text.trim();
    if (amountCentavos == null || amountCentavos <= 0 || title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid amount and description.')),
      );
      return;
    }

    setState(() => _isSaving = true);
    try {
      final editing = _editingTransaction;
      if (editing == null) {
        finance.addTransaction(
          title: title,
          amountCentavos: amountCentavos,
          type: _txType,
          category: _selectedCategory,
          walletId: _selectedWalletId,
          date: _selectedDate,
          notes: _notesController.text,
        );
      } else {
        await finance.updateTransaction(
          transactionId: editing.id,
          title: title,
          amountCentavos: amountCentavos,
          type: _txType,
          category: _selectedCategory,
          walletId: _selectedWalletId,
          date: _selectedDate,
          notes: _notesController.text,
        );
      }
    } on ValidationException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(error.message)),
        );
      }
      return;
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Transaction was not saved: $error')),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }

    if (!mounted) return;
    final wallet = finance.wallets.firstWhere(
      (w) => w.id == _selectedWalletId,
      orElse: () => finance.wallets.first,
    );
    setState(() {
      _savedWalletName = wallet.shortName;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;
    final editing = _editingTransaction != null;

    final categories = _txType == TransactionType.expense
        ? finance.budgetCategories.map((b) => b.category).toList()
        : <String>['Income', 'Transfer', 'Others'];
    if (!categories.contains(_selectedCategory)) {
      categories.add(_selectedCategory);
    }

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  onPressed: () => nav.navigate(
                    editing ? AppRoute.transactions : AppRoute.dashboard,
                  ),
                  icon: const Icon(Icons.chevron_left_rounded),
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surfaceContainerLow,
                    side: BorderSide(color: AppColors.outlineVariant),
                  ),
                ),
                Text(
                  editing ? 'Edit Transaction' : 'Add Transaction',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onSurface,
                  ),
                ),
                const SizedBox(width: 40),
              ],
            ),
            const SizedBox(height: 20),

            // Type Tabs
            Material(
              color: AppColors.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Row(
                  children: [
                    Expanded(
                      child: _TypeTab(
                        label: 'Expense',
                        icon: Icons.arrow_downward_rounded,
                        selected: _txType == TransactionType.expense,
                        onTap: () => _switchType(TransactionType.expense),
                      ),
                    ),
                    Expanded(
                      child: _TypeTab(
                        label: 'Income',
                        icon: Icons.arrow_upward_rounded,
                        selected: _txType == TransactionType.income,
                        onTap: () => _switchType(TransactionType.income),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Amount Box
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Amount',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: AppColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '₱',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primary,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          controller: _amountController,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          style: TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                            color: AppColors.onSurface,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                            filled: false,
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            const Text(
              'Description',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(hintText: 'What was this for?'),
            ),
            const SizedBox(height: 16),

            const Text(
              'Category',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ...categories.map((cat) {
                  final active = _selectedCategory == cat;
                  final label = cat == 'Transportation' ? 'Transit' : cat;
                  return ChoiceChip(
                    selected: active,
                    onSelected: (_) => setState(() => _selectedCategory = cat),
                    avatar: Icon(
                      CategoryIcon.resolve(cat, _txType),
                      size: 16,
                      color: active
                          ? AppColors.primary
                          : AppColors.onSurfaceVariant,
                    ),
                    label: Text(label),
                    selectedColor: AppColors.primaryContainer,
                    backgroundColor: AppColors.surface,
                    side: BorderSide(
                      color:
                          active ? AppColors.primary : AppColors.outlineVariant,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: active
                          ? AppColors.primary
                          : AppColors.onSurfaceVariant,
                    ),
                  );
                }),
                if (_txType == TransactionType.expense)
                  ActionChip(
                    onPressed: () =>
                        setState(() => _showNewCatInput = !_showNewCatInput),
                    avatar: Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: AppColors.primary,
                    ),
                    label: Text(
                      'Add',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.primary,
                      ),
                    ),
                    backgroundColor: AppColors.surface,
                    side: BorderSide(color: AppColors.primary.withOpacity(0.5)),
                  ),
              ],
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: (_txType == TransactionType.expense && _showNewCatInput)
                  ? Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _newCategoryController,
                              decoration: const InputDecoration(
                                hintText: 'New expense category...',
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            onPressed: _handleAddCategory,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.onPrimary,
                            ),
                            child: const Text('Add'),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    value: _selectedWalletId,
                    decoration: const InputDecoration(labelText: 'Wallet'),
                    items: finance.wallets
                        .map(
                          (w) => DropdownMenuItem(
                            value: w.id,
                            child: Text(w.name),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedWalletId = val);
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    initialValue: _selectedDate,
                    decoration: const InputDecoration(labelText: 'Date'),
                    onChanged: (val) => _selectedDate = val,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            const Text(
              'Notes (Optional)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _notesController,
              maxLines: 2,
              decoration:
                  const InputDecoration(hintText: 'Add a short note...'),
            ),

            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: _savedWalletName != null
                  ? Padding(
                      padding: const EdgeInsets.only(top: 14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.positiveContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Transaction ${editing ? 'updated' : 'saved'} to $_savedWalletName.',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.onPositiveContainer,
                              ),
                            ),
                            TextButton(
                              onPressed: () => nav.navigate(
                                editing
                                    ? AppRoute.transactions
                                    : AppRoute.dashboard,
                              ),
                              child: Text(
                                'Done',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.onPositiveContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),

            const SizedBox(height: 18),
            FilledButton(
              onPressed: _isSaving ? null : _handleSave,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.onPrimary,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                editing ? 'Save Changes' : 'Save Transaction',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TypeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selected ? AppColors.primary : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? AppColors.onPrimary
                      : AppColors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 180),
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? AppColors.onPrimary
                        : AppColors.onSurfaceVariant,
                  ),
                  child: Text(label),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
