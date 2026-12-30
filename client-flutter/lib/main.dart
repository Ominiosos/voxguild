import 'package:flutter/material.dart';
import 'core/theme.dart';
import 'state/app_controller.dart';
import 'widgets/auth_screen.dart';
import 'widgets/home_shell.dart';
import 'widgets/ominiosos_branding.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const VoxGuildApp());
}

class VoxGuildApp extends StatefulWidget {
  const VoxGuildApp({super.key});

  @override
  State<VoxGuildApp> createState() => _VoxGuildAppState();
}

class _VoxGuildAppState extends State<VoxGuildApp> {
  final AppController _controller = AppController();

  @override
  void initState() {
    super.initState();
    _controller.bootstrap();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final Widget activeScreen;
        if (_controller.initializing) {
          activeScreen = const _StartupSplashScreen(key: ValueKey('splash'));
        } else if (_controller.currentUser == null) {
          activeScreen = AuthScreen(
            key: const ValueKey('auth'),
            controller: _controller,
          );
        } else {
          activeScreen = HomeShell(
            key: ValueKey('home_${_controller.currentUser!.id}'),
            controller: _controller,
          );
        }

        return MaterialApp(
          title: 'Sussurros • Ominiosos',
          debugShowCheckedModeBanner: false,
          theme: buildVoxTheme(_controller.userPrefs),
          home: AnimatedSwitcher(
            duration: const Duration(milliseconds: 420),
            reverseDuration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutExpo,
            switchOutCurve: Curves.easeInQuad,
            transitionBuilder: (child, animation) {
              return FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.975, end: 1.0).animate(animation),
                  child: child,
                ),
              );
            },
            child: activeScreen,
          ),
        );
      },
    );
  }
}

class _StartupSplashScreen extends StatefulWidget {
  const _StartupSplashScreen({super.key});

  @override
  State<_StartupSplashScreen> createState() => _StartupSplashScreenState();
}

class _StartupSplashScreenState extends State<_StartupSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: VoxColors.ominiososBlack,
      body: OminiososTopographicBackdrop(
        lineOpacity: 0.065,
        showCornerRings: true,
        child: Center(
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0.0, end: 1.0),
            duration: const Duration(milliseconds: 520),
            curve: Curves.easeOutExpo,
            builder: (context, reveal, child) {
              return Opacity(
                opacity: reveal,
                child: Transform.translate(
                  offset: Offset(0, (1.0 - reveal) * 18.0),
                  child: child,
                ),
              );
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                AnimatedBuilder(
                  animation: _pulseCtrl,
                  builder: (context, child) {
                    final glow = 0.14 + (_pulseCtrl.value * 0.18);
                    return Container(
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: VoxColors.graphiteSidebar,
                        borderRadius: BorderRadius.circular(26),
                        border: Border.all(
                          color: VoxColors.ominiososGold.withValues(alpha: 0.55),
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: VoxColors.ominiososGold.withValues(alpha: glow),
                            blurRadius: 28,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      alignment: Alignment.center,
                      child: child,
                    );
                  },
                  child: const OminiososMonogram(height: 40, opacity: 1.0),
                ),
                const SizedBox(height: 20),
                const Text(
                  'SUSSURROS',
                  style: TextStyle(
                    fontFamily: 'Raleway',
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 3.2,
                    color: VoxColors.ominiososCream,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'OMINIOSOS • CONECTANDO SANTUÁRIOS',
                  style: TextStyle(
                    fontFamily: 'JetBrainsMono',
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                    color: VoxColors.textMuted,
                  ),
                ),
                const SizedBox(height: 22),
                SizedBox(
                  width: 148,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      minHeight: 3,
                      backgroundColor: VoxColors.graphiteElevated,
                      valueColor: AlwaysStoppedAnimation<Color>(VoxColors.ominiososGold),
                    ),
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
