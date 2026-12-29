import 'package:flutter/material.dart';
import 'core/theme.dart';
import 'state/app_controller.dart';
import 'widgets/auth_screen.dart';
import 'widgets/home_shell.dart';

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
        return MaterialApp(
          title: 'BadRolls • Ominiosos',
          debugShowCheckedModeBanner: false,
          theme: buildVoxTheme(_controller.userPrefs),
          home: _controller.initializing
              ? Scaffold(
                  backgroundColor: VoxColors.graphiteDeepest,
                  body: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image.asset(
                          'assets/images/badrolls_logo.png',
                          width: 112,
                          height: 112,
                          fit: BoxFit.contain,
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: VoxColors.blurple,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : _controller.currentUser == null
                  ? AuthScreen(controller: _controller)
                  : HomeShell(controller: _controller),
        );
      },
    );
  }
}
