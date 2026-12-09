import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'desktop/desktop_shell.dart';
import 'desktop/window_host.dart';
import 'state/app_controller.dart';
import 'state/app_scope.dart';
import 'ui/screens/shell_screen.dart';
import 'ui/screens/splash_screen.dart';

class ResonanceApp extends StatefulWidget {
  /// Com [host] o app abre a interface de computador (janela, bandeja, teclado);
  /// sem ele, a interface de celular/tablet.
  const ResonanceApp({super.key, required this.controller, this.host});
  final AppController controller;
  final WindowHost? host;

  @override
  State<ResonanceApp> createState() => _ResonanceAppState();
}

class _ResonanceAppState extends State<ResonanceApp>
    with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  late bool _splash = widget.host == null;
  Timer? _timer;
  StreamSubscription<String>? _errors;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Ao voltar ao app, confere se a pasta Music mudou enquanto ele estava fora.
    if (state == AppLifecycleState.resumed) widget.controller.onResumed();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.controller.init();
    if (_splash) {
      _timer = Timer(const Duration(milliseconds: 1700), () {
        if (mounted) setState(() => _splash = false);
      });
    }
    _errors = widget.controller.handler.errors.listen((msg) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 5)),
        );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _errors?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final desktop = host != null;
    return AppScope(
      controller: widget.controller,
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) => MaterialApp(
          title: 'RESONANCE',
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: _messenger,
          themeMode: widget.controller.themeMode,
          theme: buildTheme(RTheme.light, desktop: desktop),
          darkTheme: buildTheme(RTheme.dark, desktop: desktop),
          builder: (context, child) {
            final dark = context.rt.isDark;
            final icons = dark ? Brightness.light : Brightness.dark;
            return AnnotatedRegion<SystemUiOverlayStyle>(
              value: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
                systemNavigationBarContrastEnforced: false,
                statusBarIconBrightness: icons,
                systemNavigationBarIconBrightness: icons,
              ),
              child: child!,
            );
          },
          home: host != null
              ? DesktopShell(host: host)
              : AnimatedSwitcher(
                  duration: const Duration(milliseconds: 400),
                  child: _splash
                      ? const SplashScreen(key: ValueKey('splash'))
                      : const ShellScreen(key: ValueKey('shell')),
                ),
        ),
      ),
    );
  }
}
