import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'controllers/app_scope.dart';
import 'controllers/auth_controller.dart';
import 'controllers/finance_controller.dart';
import 'controllers/navigation_controller.dart';
import 'controllers/sync_controller.dart';
import 'core/security/biometric_pin_service.dart';
import 'core/security/crypto_key_service.dart';
import 'core/security/secure_storage_service.dart';
import 'data_sources/local/daos/budget_dao.dart';
import 'data_sources/local/daos/category_dao.dart';
import 'data_sources/local/daos/profile_dao.dart';
import 'data_sources/local/daos/sync_queue_dao.dart';
import 'data_sources/local/daos/transaction_dao.dart';
import 'data_sources/local/daos/wallet_dao.dart';
import 'data_sources/local/local_database_manager.dart';
import 'data_sources/remote/auth_remote_api.dart';
import 'data_sources/remote/budget_remote_api.dart';
import 'data_sources/remote/profile_remote_api.dart';
import 'data_sources/remote/supabase_client_provider.dart';
import 'data_sources/remote/sync_remote_api.dart';
import 'data_sources/remote/transaction_remote_api.dart';
import 'data_sources/remote/wallet_remote_api.dart';
import 'repositories/auth_repository.dart';
import 'repositories/budget_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/profile_repository.dart';
import 'repositories/transaction_repository.dart';
import 'repositories/wallet_repository.dart';
import 'services/auth_service.dart';
import 'services/connectivity_service.dart';
import 'services/seed_bootstrap_service.dart';
import 'sync/sync_engine.dart';
import 'theme/app_theme.dart';
import 'views/add_transaction_view.dart';
import 'views/login_view.dart';
import 'views/main_shell_view.dart';
import 'views/splash_view.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final secureStorage = SecureStorageService();
  await SupabaseClientProvider.initializeIfConfigured(secureStorage);
  runApp(InOutApp(secureStorage: secureStorage));
}

class _AppScrollBehavior extends MaterialScrollBehavior {
  const _AppScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
      };
}

class InOutApp extends StatefulWidget {
  final SecureStorageService? secureStorage;

  const InOutApp({super.key, this.secureStorage});

  @override
  State<InOutApp> createState() => _InOutAppState();
}

class _InOutAppState extends State<InOutApp> {
  late final SecureStorageService _secureStorage =
      widget.secureStorage ?? SecureStorageService();
  late final CryptoKeyService _cryptoKeyService =
      CryptoKeyService(_secureStorage);
  late final BiometricPinService _biometricPinService =
      BiometricPinService(_secureStorage);
  late final LocalDatabaseManager _dbManager =
      LocalDatabaseManager(_cryptoKeyService);
  late final ConnectivityService _connectivity = ConnectivityService();

  // DAOs
  final _profileDao = ProfileDao();
  final _walletDao = WalletDao();
  final _categoryDao = CategoryDao();
  final _budgetDao = BudgetDao();
  final _transactionDao = TransactionDao();
  final _syncQueueDao = SyncQueueDao();

  // Remote APIs
  final _authRemoteApi = AuthRemoteApi();
  final _profileRemoteApi = ProfileRemoteApi();
  final _walletRemoteApi = WalletRemoteApi();
  final _transactionRemoteApi = TransactionRemoteApi();
  final _budgetRemoteApi = BudgetRemoteApi();
  final _syncRemoteApi = SyncRemoteApi();

  // Services & Sync Engine
  late final _seedBootstrapService = SeedBootstrapService(
    profileDao: _profileDao,
    walletDao: _walletDao,
    categoryDao: _categoryDao,
    budgetDao: _budgetDao,
    transactionDao: _transactionDao,
    syncQueueDao: _syncQueueDao,
  );
  late final _authService = AuthService(
    authRemoteApi: _authRemoteApi,
    connectivity: _connectivity,
    secureStorage: _secureStorage,
  );
  late final _syncEngine = SyncEngine(
    dbManager: _dbManager,
    connectivity: _connectivity,
    authRemoteApi: _authRemoteApi,
    profileRemoteApi: _profileRemoteApi,
    walletRemoteApi: _walletRemoteApi,
    transactionRemoteApi: _transactionRemoteApi,
    budgetRemoteApi: _budgetRemoteApi,
    syncRemoteApi: _syncRemoteApi,
    profileDao: _profileDao,
    walletDao: _walletDao,
    categoryDao: _categoryDao,
    budgetDao: _budgetDao,
    transactionDao: _transactionDao,
    syncQueueDao: _syncQueueDao,
  );

  // Repositories
  late final _profileRepo = ProfileRepository(
    dbManager: _dbManager,
    profileDao: _profileDao,
    syncQueueDao: _syncQueueDao,
  );
  late final _walletRepo = WalletRepository(
    dbManager: _dbManager,
    walletDao: _walletDao,
    syncQueueDao: _syncQueueDao,
  );
  late final _categoryRepo = CategoryRepository(
    dbManager: _dbManager,
    categoryDao: _categoryDao,
    syncQueueDao: _syncQueueDao,
  );
  late final _budgetRepo = BudgetRepository(
    dbManager: _dbManager,
    budgetDao: _budgetDao,
    categoryDao: _categoryDao,
    syncQueueDao: _syncQueueDao,
    categoryRepository: _categoryRepo,
  );
  late final _txRepo = TransactionRepository(
    dbManager: _dbManager,
    transactionDao: _transactionDao,
    walletDao: _walletDao,
    syncQueueDao: _syncQueueDao,
    categoryRepository: _categoryRepo,
  );
  late final _authRepo = AuthRepository(
    authService: _authService,
    dbManager: _dbManager,
    seedBootstrapService: _seedBootstrapService,
    secureStorage: _secureStorage,
    syncEngine: _syncEngine,
  );

  // Controllers
  late final SyncController _syncController = SyncController(
    syncEngine: _syncEngine,
    connectivity: _connectivity,
    syncRemoteApi: _syncRemoteApi,
  );
  late final FinanceController _financeController = FinanceController(
    dbManager: _dbManager,
    profileRepo: _profileRepo,
    walletRepo: _walletRepo,
    budgetRepo: _budgetRepo,
    txRepo: _txRepo,
    seedBootstrapService: _seedBootstrapService,
    biometricPinService: _biometricPinService,
    secureStorage: _secureStorage,
    onPersistedMutation: () async {
      await _syncController.refreshStatus();
      await _syncController.triggerSync(
        biometricEnabled: _financeController.settings.biometricEnabled,
        pinEnabled: _financeController.settings.pinEnabled,
      );
    },
  );
  late final AuthController _authController = AuthController(
    authRepository: _authRepo,
    financeController: _financeController,
    syncController: _syncController,
    biometricPinService: _biometricPinService,
  );
  final NavigationController _navigationController = NavigationController();

  late final Listenable _mergedNotifier = Listenable.merge([
    _financeController,
    _navigationController,
    _authController,
    _syncController,
  ]);

  @override
  void initState() {
    super.initState();
    _syncController.attachDataPulledCallback((userId) async {
      await _financeController.loadFromDatabase(userId);
    });
  }

  @override
  void dispose() {
    _financeController.dispose();
    _navigationController.dispose();
    _authController.dispose();
    _syncController.dispose();
    _connectivity.dispose();
    _dbManager.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      finance: _financeController,
      navigation: _navigationController,
      auth: _authController,
      sync: _syncController,
      notifier: _mergedNotifier,
      child: ListenableBuilder(
        listenable: _financeController,
        builder: (context, _) {
          final isDark = _financeController.settings.darkMode;
          AppColors.isDark = isDark;
          return MaterialApp(
            title: 'InOut — Where is my money?',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: isDark ? ThemeMode.dark : ThemeMode.light,
            themeAnimationDuration: const Duration(milliseconds: 180),
            themeAnimationCurve: Curves.easeOutCubic,
            scrollBehavior: const _AppScrollBehavior(),
            home: const _AppRouter(),
          );
        },
      ),
    );
  }
}

class _AppRouter extends StatelessWidget {
  const _AppRouter();

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    final route = scope.navigation.currentRoute;
    final Widget screen = switch (route) {
      AppRoute.splash => const SplashView(key: ValueKey('splash')),
      AppRoute.login => const LoginView(key: ValueKey('login')),
      AppRoute.addTransaction =>
        const AddTransactionView(key: ValueKey('add_transaction')),
      _ => scope.finance.isAuthenticated
          ? const MainShellView(key: ValueKey('main_shell'))
          : const LoginView(key: ValueKey('login')),
    };

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.02),
          end: Offset.zero,
        ).animate(animation);
        return FadeTransition(
          opacity: animation,
          child: SlideTransition(position: slide, child: child),
        );
      },
      child: screen,
    );
  }
}
