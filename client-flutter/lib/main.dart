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
          title: 'VoxGuild',
          debugShowCheckedModeBanner: false,
          theme: buildVoxTheme(_controller.userPrefs),
          home: _controller.initializing
              ? Scaffold(
                  backgroundColor: VoxColors.graphiteDeepest,
                  body: Center(
                    child: CircularProgressIndicator(color: VoxColors.blurple),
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
