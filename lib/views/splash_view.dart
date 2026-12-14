import 'dart:async';

import 'package:flutter/material.dart';

import '../controllers/app_scope.dart';
import '../controllers/navigation_controller.dart';
import '../theme/app_theme.dart';

class SplashView extends StatefulWidget {
  const SplashView({super.key});

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _bgFade;
  late final Animation<double> _logoFade;
  late final Animation<double> _logoLift;
  late final Animation<double> _txSlide;
  late final Animation<double> _txOpacity;
  late final Animation<double> _walletSettle;
  late final Animation<double> _brandOpacity;
  late final Animation<double> _brandLift;
  late final Animation<double> _taglineOpacity;
  late final Animation<double> _barProgress;
  late final Animation<double> _footerOpacity;
  Timer? _autoNavTimer;
  Future<bool>? _sessionCheckFuture;
  bool _checkStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_checkStarted) return;
    _checkStarted = true;
    final auth = AppScope.of(context).auth;
    if (auth != null && auth.isCloudConfigured) {
      _sessionCheckFuture = auth.tryRestoreSessionOnLaunch();
    }
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    );

    _bgFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.15, curve: Curves.easeOut),
    );
    _logoFade = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.06, 0.30, curve: Curves.easeOutCubic),
    );
    _logoLift = Tween<double>(begin: 14, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.06, 0.32, curve: Curves.easeOutCubic),
      ),
    );
    _txSlide = Tween<double>(begin: -7, end: 2).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.18, 0.56, curve: Curves.easeOutCubic),
      ),
    );
    _txOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.18, 0.38, curve: Curves.easeOut),
    );
    _walletSettle = TweenSequence<double>([
      TweenSequenceItem(tween: Tween(begin: 0.96, end: 1.04), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.04, end: 1.0), weight: 50),
    ]).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.36, 0.62, curve: Curves.easeOutCubic),
      ),
    );
    _brandOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.62, curve: Curves.easeOutCubic),
    );
    _brandLift = Tween<double>(begin: 6, end: 0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.40, 0.62, curve: Curves.easeOutCubic),
      ),
    );
    _taglineOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.54, 0.76, curve: Curves.easeOut),
    );
    _barProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.66, 1.0, curve: Curves.easeOutCubic),
    );
    _footerOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.72, 0.94, curve: Curves.easeOut),
    );

    _controller.forward();
    _autoNavTimer = Timer(const Duration(milliseconds: 2750), _goToNext);
  }

  Future<void> _goToNext() async {
    _autoNavTimer?.cancel();
    if (!mounted) return;
    final scope = AppScope.of(context);
    var restored = false;
    if (_sessionCheckFuture != null) {
      try {
        restored = await _sessionCheckFuture!;
      } catch (_) {
        restored = false;
      }
    }
    if (!mounted) return;
    scope.navigation.navigate(
      restored ? AppRoute.dashboard : AppRoute.login,
    );
  }

  @override
  void dispose() {
    _autoNavTimer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppLightColors.surface,
      body: SafeArea(
        child: FadeTransition(
          opacity: _bgFade,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 40,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const SizedBox(height: 36),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        FadeTransition(
                          opacity: _logoFade,
                          child: AnimatedBuilder(
                            animation: _logoLift,
                            builder: (context, child) => Transform.translate(
                              offset: Offset(0, _logoLift.value),
                              child: child,
                            ),
                            child: Container(
                              width: 76,
                              height: 76,
                              decoration: BoxDecoration(
                                color: AppLightColors.primary,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              alignment: Alignment.center,
                              child: RepaintBoundary(
                                child: AnimatedBuilder(
                                  animation: _controller,
                                  builder: (context, _) => CustomPaint(
                                    size: const Size.square(40),
                                    painter: _SplashWalletPainter(
                                      txOffsetY: _txSlide.value,
                                      txOpacity: _txOpacity.value,
                                      walletScaleY: _walletSettle.value,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        FadeTransition(
                          opacity: _brandOpacity,
                          child: AnimatedBuilder(
                            animation: _brandLift,
                            builder: (context, child) => Transform.translate(
                              offset: Offset(0, _brandLift.value),
                              child: child,
                            ),
                            child: const Text(
                              'InOut',
                              style: TextStyle(
                                fontSize: 32,
                                height: 1.12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.6,
                                color: AppLightColors.primary,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FadeTransition(
                          opacity: _taglineOpacity,
                          child: const Text(
                            'Where is my money?',
                            style: TextStyle(
                              fontSize: 15,
                              height: 1.33,
                              fontWeight: FontWeight.w500,
                              color: AppLightColors.onSurfaceVariant,
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        FadeTransition(
                          opacity: _taglineOpacity,
                          child: Container(
                            width: 112,
                            height: 3,
                            decoration: BoxDecoration(
                              color: AppLightColors.secondary.withOpacity(0.45),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            alignment: Alignment.centerLeft,
                            child: RepaintBoundary(
                              child: AnimatedBuilder(
                                animation: _barProgress,
                                builder: (context, child) =>
                                    FractionallySizedBox(
                                  widthFactor: _barProgress.value,
                                  child: child,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppLightColors.primary,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    FadeTransition(
                      opacity: _footerOpacity,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton.icon(
                            onPressed: _goToNext,
                            style: TextButton.styleFrom(
                              foregroundColor: AppLightColors.primary,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                            ),
                            icon: const Text(
                              'Continue',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            label: const Icon(
                              Icons.arrow_forward_rounded,
                              size: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Personal Finance & Wallet Tracker',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              letterSpacing: 0.2,
                              color: AppLightColors.outline,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SplashWalletPainter extends CustomPainter {
  final double txOffsetY;
  final double txOpacity;
  final double walletScaleY;

  const _SplashWalletPainter({
    required this.txOffsetY,
    required this.txOpacity,
    required this.walletScaleY,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 40.0;

    // Single soft-blue transaction pill gliding smoothly into the wallet
    final txPaint = Paint()
      ..color = AppLightColors.secondary.withOpacity(txOpacity.clamp(0.0, 1.0))
      ..style = PaintingStyle.fill;
    final txRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(15 * s, (6 + txOffsetY) * s, 10 * s, 5 * s),
      Radius.circular(2.5 * s),
    );
    canvas.drawRRect(txRect, txPaint);

    canvas.save();
    canvas.translate(20 * s, 24 * s);
    canvas.scale(1.0, walletScaleY);
    canvas.translate(-20 * s, -24 * s);

    // Clean flat wallet outline
    final walletStroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final bodyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(8 * s, 14 * s, 24 * s, 17 * s),
      Radius.circular(4 * s),
    );
    canvas.drawRRect(bodyRect, walletStroke);

    // Soft-blue wallet pocket divider line & clasp
    final accentStroke = Paint()
      ..color = AppLightColors.secondary
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.75 * s
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(8 * s, 19.5 * s), Offset(32 * s, 19.5 * s), accentStroke);

    final claspPaint = Paint()
      ..color = AppLightColors.secondary
      ..style = PaintingStyle.fill;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24 * s, 22.5 * s, 6 * s, 4 * s),
        Radius.circular(1.5 * s),
      ),
      claspPaint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SplashWalletPainter oldDelegate) {
    return oldDelegate.txOffsetY != txOffsetY ||
        oldDelegate.txOpacity != txOpacity ||
        oldDelegate.walletScaleY != walletScaleY;
  }
}
