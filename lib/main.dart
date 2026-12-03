import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'controllers/app_scope.dart';
import 'controllers/finance_controller.dart';
import 'controllers/navigation_controller.dart';
import 'theme/app_theme.dart';
import 'views/add_transaction_view.dart';
import 'views/login_view.dart';
import 'views/main_shell_view.dart';
import 'views/splash_view.dart';

void main() {
  runApp(const InOutApp());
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
  const InOutApp({super.key});

  @override
  State<InOutApp> createState() => _InOutAppState();
}

class _InOutAppState extends State<InOutApp> {
  final FinanceController _financeController = FinanceController();
  final NavigationController _navigationController = NavigationController();
  late final Listenable _mergedNotifier = Listenable.merge([
    _financeController,
    _navigationController,
  ]);

  @override
  void dispose() {
    _financeController.dispose();
    _navigationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      finance: _financeController,
      navigation: _navigationController,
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
            themeAnimationDuration: const Duration(milliseconds: 240),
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
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) {
        final slide = Tween<Offset>(
          begin: const Offset(0, 0.03),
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
