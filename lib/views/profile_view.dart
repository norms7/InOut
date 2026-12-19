import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/finance_controller.dart';
import '../controllers/navigation_controller.dart';
import '../models/transaction_conflict_model.dart';
import '../theme/app_theme.dart';
import '../widgets/transaction_conflict_card.dart';

enum _SettingsPanel { account, security, help, conflicts }

class ProfileView extends StatefulWidget {
  const ProfileView({super.key});

  @override
  State<ProfileView> createState() => _ProfileViewState();
}

class _ProfileViewState extends State<ProfileView> {
  _SettingsPanel? _openPanel;
  late TextEditingController _nameController;
  late TextEditingController _emailController;
  bool _initialized = false;
  String? _savedNotice;
  Future<List<TransactionConflictModel>>? _conflictsFuture;
  String? _resolvingMutationId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    final user = AppScope.of(context).finance.user;
    _nameController = TextEditingController(text: user.name);
    _emailController = TextEditingController(text: user.email);
    _initialized = true;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _togglePanel(_SettingsPanel panel) {
    final opening = _openPanel != panel;
    setState(() {
      _openPanel = _openPanel == panel ? null : panel;
      _savedNotice = null;
    });
    if (opening && panel == _SettingsPanel.conflicts) {
      _conflictsFuture =
          AppScope.of(context).finance.loadOpenTransactionConflicts();
    }
  }

  Future<void> _resolveConflict(
    FinanceController finance,
    TransactionConflictModel conflict, {
    required bool keepLocal,
  }) async {
    final title = conflict.isTransferPair
        ? keepLocal
            ? 'Keep the local transfer deletion?'
            : 'Use the server transfer pair?'
        : keepLocal
            ? 'Keep this transaction?'
            : 'Use server version?';
    final content = conflict.isTransferPair
        ? keepLocal
            ? conflict.remoteTransferIsDeleted
                ? 'Both server transfer legs are already deleted. The local pair will be marked synchronized without retrying a one-sided change.'
                : 'The paired deletion will be retried using the latest version of both server legs. The server must confirm it before it is synchronized.'
            : 'Both local transfer legs will be replaced together by the server pair, and both wallet totals will be adjusted in one local transaction. Both snapshots are retained.'
        : keepLocal
            ? 'Your version will be retried against server version ${conflict.remoteVersion}. The server must confirm it before it is synchronized.'
            : conflict.remoteTransaction == null
                ? 'No transaction exists on the server. Choosing this removes the local transaction and reverses its wallet effect. Both saved snapshots are retained.'
                : 'The local transaction will be replaced by the latest server version, and wallet totals will be adjusted. Both saved snapshots are retained.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _resolvingMutationId = conflict.mutationId);
    try {
      await finance.resolveTransactionConflict(
        mutationId: conflict.mutationId,
        keepLocal: keepLocal,
      );
      _conflictsFuture = finance.loadOpenTransactionConflicts();
      if (mounted) setState(() {});
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Conflict was not changed: $error')),
      );
    } finally {
      if (mounted) setState(() => _resolvingMutationId = null);
    }
  }

  Widget _buildConflictsPanel(FinanceController finance) {
    final future = _conflictsFuture;
    if (future == null) {
      return const Text('Open this panel to load saved transaction conflicts.');
    }
    return FutureBuilder<List<TransactionConflictModel>>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          );
        }
        if (snapshot.hasError) {
          return const Text('Saved conflicts could not be loaded.');
        }
        final conflicts = snapshot.data ?? const [];
        if (conflicts.isEmpty) {
          return Text(
            'No unresolved transaction conflicts.',
            style: TextStyle(color: AppColors.onSurfaceVariant),
          );
        }
        return Column(
          children: [
            Text(
              'Choose which version to keep. Your choice is saved locally; a local version is not considered synchronized until the server confirms it.',
              style: TextStyle(
                fontSize: 12,
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            for (final conflict in conflicts)
              TransactionConflictCard(
                conflict: conflict,
                wallets: finance.wallets,
                resolving: _resolvingMutationId == conflict.mutationId,
                onKeepLocal: () => _resolveConflict(
                  finance,
                  conflict,
                  keepLocal: true,
                ),
                onUseRemote: () => _resolveConflict(
                  finance,
                  conflict,
                  keepLocal: false,
                ),
              ),
          ],
        );
      },
    );
  }

  void _saveAccount() {
    AppScope.of(context).finance.updateUser(
          name: _nameController.text,
          email: _emailController.text,
        );
    setState(() => _savedNotice = 'Account settings updated.');
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final finance = scope.finance;
    final nav = scope.navigation;
    final user = finance.user;
    final settings = finance.settings;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
      children: [
        Text(
          'Profile',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.4,
            color: AppColors.onSurface,
          ),
        ),
        const SizedBox(height: 20),

        // Profile Card
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Text(
                  user.initials,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onPrimary,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.name,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: AppColors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      user.email,
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Settings List
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: AppColors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              _SettingsRow(
                icon: Icons.account_balance_wallet_outlined,
                iconBg: AppColors.primaryContainer,
                title: 'Manage Wallets',
                onTap: () => nav.navigate(AppRoute.wallets),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.sync_problem_outlined,
                iconBg: AppColors.surfaceContainer,
                title: 'Transaction Conflicts',
                expanded: _openPanel == _SettingsPanel.conflicts,
                onTap: () => _togglePanel(_SettingsPanel.conflicts),
              ),
              const Divider(height: 1),
              ListTile(
                onTap: () =>
                    finance.updateSettings(darkMode: !settings.darkMode),
                leading: Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    settings.darkMode
                        ? Icons.dark_mode_rounded
                        : Icons.light_mode_outlined,
                    size: 18,
                    color: AppColors.primaryAccent,
                  ),
                ),
                title: Text(
                  'Dark Mode',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.onSurface,
                  ),
                ),
                subtitle: Text(
                  settings.darkMode
                      ? 'Dark theme active'
                      : 'Light theme active',
                  style: TextStyle(
                    fontSize: 12,
                    color: AppColors.onSurfaceVariant,
                  ),
                ),
                trailing: Switch.adaptive(
                  value: settings.darkMode,
                  onChanged: (val) => finance.updateSettings(darkMode: val),
                ),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.settings_outlined,
                iconBg: AppColors.surfaceContainer,
                title: 'Account Settings',
                expanded: _openPanel == _SettingsPanel.account,
                onTap: () => _togglePanel(_SettingsPanel.account),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.shield_outlined,
                iconBg: AppColors.surfaceContainer,
                title: 'Security',
                expanded: _openPanel == _SettingsPanel.security,
                onTap: () => _togglePanel(_SettingsPanel.security),
              ),
              const Divider(height: 1),
              _SettingsRow(
                icon: Icons.help_outline_rounded,
                iconBg: AppColors.surfaceContainer,
                title: 'Help and Support',
                expanded: _openPanel == _SettingsPanel.help,
                onTap: () => _togglePanel(_SettingsPanel.help),
              ),
            ],
          ),
        ),

        AnimatedSize(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            switchInCurve: Curves.easeOutCubic,
            child: switch (_openPanel) {
              _SettingsPanel.account => Padding(
                  key: const ValueKey('panel_account'),
                  padding: const EdgeInsets.only(top: 16),
                  child: _PanelContainer(
                    title: 'Account Settings',
                    onClose: () => setState(() => _openPanel = null),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Currency: ${settings.currency} • Notifications ${settings.notificationsEnabled ? 'enabled' : 'paused'}',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.onSecondaryContainer,
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Display Name',
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Email Address',
                          ),
                        ),
                        const SizedBox(height: 8),
                        Material(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile.adaptive(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            tileColor: Colors.transparent,
                            title: Text(
                              'Budget alert notifications',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.onSurface,
                              ),
                            ),
                            value: settings.notificationsEnabled,
                            onChanged: (val) => finance.updateSettings(
                              notificationsEnabled: val,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _savedNotice ?? '',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: AppColors.positive,
                              ),
                            ),
                            FilledButton(
                              onPressed: _saveAccount,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: AppColors.onPrimary,
                              ),
                              child: const Text('Save Changes'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              _SettingsPanel.security => Padding(
                  key: const ValueKey('panel_security'),
                  padding: const EdgeInsets.only(top: 16),
                  child: _PanelContainer(
                    title: 'Security',
                    onClose: () => setState(() => _openPanel = null),
                    child: Column(
                      children: [
                        Material(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile.adaptive(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            tileColor: Colors.transparent,
                            title: Text(
                              'Biometric unlock',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.onSurface,
                              ),
                            ),
                            value: settings.biometricEnabled,
                            onChanged: (val) =>
                                finance.updateSettings(biometricEnabled: val),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Material(
                          color: AppColors.surface,
                          borderRadius: BorderRadius.circular(10),
                          clipBehavior: Clip.antiAlias,
                          child: SwitchListTile.adaptive(
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            tileColor: Colors.transparent,
                            title: Text(
                              '6-digit PIN lock active',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.onSurface,
                              ),
                            ),
                            value: settings.pinEnabled,
                            onChanged: (val) =>
                                finance.updateSettings(pinEnabled: val),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              _SettingsPanel.help => Padding(
                  key: const ValueKey('panel_help'),
                  padding: const EdgeInsets.only(top: 16),
                  child: _PanelContainer(
                    title: 'Help and Support',
                    onClose: () => setState(() => _openPanel = null),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Contact support@inout.ph for assistance with linked wallets, budgets, or transaction exports.',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.onSecondaryContainer,
                          ),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await finance.resetDemoData();
                            if (!mounted) return;
                            _nameController.text = finance.user.name;
                            _emailController.text = finance.user.email;
                            setState(() => _openPanel = null);
                          },
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Restore Default Sample Data'),
                          style: OutlinedButton.styleFrom(
                            backgroundColor: AppColors.surface,
                            foregroundColor: AppColors.onSurface,
                          ),
                        ),
                        if (scope.auth?.isCloudConfigured ?? false) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () async {
                                    final messenger =
                                        ScaffoldMessenger.of(context);
                                    try {
                                      await scope.sync?.exportUserData();
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Account data export prepared.',
                                          ),
                                        ),
                                      );
                                    } catch (_) {
                                      messenger.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Connect to the internet to export cloud data.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: AppColors.surface,
                                    foregroundColor: AppColors.onSurface,
                                  ),
                                  child: const Text('Export Data'),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Delete Account?'),
                                        content: const Text(
                                          'This permanently deletes your cloud ledger and signs you out of InOut.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(false),
                                            child: const Text('Cancel'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(true),
                                            child: Text(
                                              'Delete',
                                              style: TextStyle(
                                                color: AppColors.negative,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed != true || !mounted) return;
                                    final deleted =
                                        await scope.auth!.deleteAccount();
                                    if (!mounted) return;
                                    if (deleted) {
                                      nav.navigate(AppRoute.login);
                                    }
                                  },
                                  style: OutlinedButton.styleFrom(
                                    backgroundColor: AppColors.surface,
                                    foregroundColor: AppColors.negative,
                                  ),
                                  child: const Text('Delete Account'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              _SettingsPanel.conflicts => Padding(
                  key: const ValueKey('panel_conflicts'),
                  padding: const EdgeInsets.only(top: 16),
                  child: _PanelContainer(
                    title: 'Transaction Conflicts',
                    onClose: () => setState(() => _openPanel = null),
                    child: _buildConflictsPanel(finance),
                  ),
                ),
              null => const SizedBox.shrink(key: ValueKey('panel_none')),
            },
          ),
        ),

        const SizedBox(height: 20),

        // Logout
        OutlinedButton.icon(
          onPressed: () async {
            if (scope.auth != null) {
              await scope.auth!.signOut();
            } else {
              finance.logout();
            }
            if (!mounted) return;
            nav.navigate(AppRoute.login);
          },
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text(
            'Logout',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.negative,
            side: BorderSide(color: AppColors.outlineVariant),
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final String title;
  final bool expanded;
  final VoidCallback onTap;

  const _SettingsRow({
    required this.icon,
    required this.iconBg,
    required this.title,
    this.expanded = false,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
        child: Icon(icon, size: 18, color: AppColors.primary),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.onSurface,
        ),
      ),
      trailing: AnimatedRotation(
        turns: expanded ? 0.25 : 0.0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        child: Icon(
          Icons.chevron_right_rounded,
          size: 18,
          color: AppColors.outline,
        ),
      ),
    );
  }
}

class _PanelContainer extends StatelessWidget {
  final String title;
  final VoidCallback onClose;
  final Widget child;

  const _PanelContainer({
    required this.title,
    required this.onClose,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.secondaryContainer.withOpacity(0.7),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryAccent,
                  ),
                ),
                TextButton(
                  onPressed: onClose,
                  child: Text(
                    'Close',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.primaryAccent,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}
