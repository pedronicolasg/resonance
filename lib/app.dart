import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'design/design.dart';
import 'desktop/desktop_shell.dart';
import 'downloads/download_indicator.dart';
import 'downloads/download_sheet.dart';
import 'desktop/window_host.dart';
import 'state/app_controller.dart';
import 'state/app_scope.dart';
import 'sync/phone_sync.dart';
import 'ui/screens/shell_screen.dart';
import 'ui/screens/splash_screen.dart';
import 'ui/widgets/cover_preloader.dart';

class ResonanceApp extends StatefulWidget {
  /// Com [host] o app abre a interface de computador (janela, bandeja, teclado);
  /// sem ele, a interface de celular/tablet.
  const ResonanceApp({
    super.key,
    required this.controller,
    this.host,
    this.phoneSync,
  });
  final AppController controller;
  final WindowHost? host;

  /// Sincronização com o celular por USB (só no computador).
  final PhoneSync? phoneSync;

  @override
  State<ResonanceApp> createState() => _ResonanceAppState();
}

class _ResonanceAppState extends State<ResonanceApp>
    with WidgetsBindingObserver {
  final _messenger = GlobalKey<ScaffoldMessengerState>();
  final _navigator = GlobalKey<NavigatorState>();
  late bool _splash = widget.host == null;
  Timer? _timer;
  StreamSubscription<String>? _errors;
  StreamSubscription<String>? _notices;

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
    void show(String msg) {
      _messenger.currentState
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 5)),
        );
    }

    _errors = widget.controller.handler.errors.listen(show);
    _notices = widget.controller.notices.listen(show);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _errors?.cancel();
    _notices?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final host = widget.host;
    final desktop = host != null;
    final theme = buildTheme(desktop: desktop);
    return AppScope(
      controller: widget.controller,
      child: MaterialApp(
        title: 'RESONANCE',
        debugShowCheckedModeBanner: false,
        scaffoldMessengerKey: _messenger,
        navigatorKey: _navigator,
        themeMode: ThemeMode.dark,
        theme: theme,
        darkTheme: theme,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: const SystemUiOverlayStyle(
            statusBarColor: Colors.transparent,
            systemNavigationBarColor: Colors.transparent,
            systemNavigationBarContrastEnforced: false,
            statusBarIconBrightness: Brightness.light,
            systemNavigationBarIconBrightness: Brightness.light,
          ),
          child: Stack(
            children: [
              Positioned.fill(child: child!),
              // Download em andamento: ícone flutuante com o progresso, sobre
              // qualquer tela, sem prender o usuário num popup.
              DownloadIndicator(
                app: widget.controller,
                bottom: desktop ? 112 : 168,
                onOpen: () {
                  final ctx = _navigator.currentContext;
                  if (ctx == null) return;
                  if (desktop) {
                    showDownloadDialog(ctx, widget.controller);
                  } else {
                    openDownloadSheet(ctx, widget.controller);
                  }
                },
              ),
            ],
          ),
        ),
        home: CoverPreloader(
          child: host != null
              ? DesktopShell(host: host, phoneSync: widget.phoneSync)
              : AnimatedSwitcher(
                  duration: Motion.slow,
                  switchInCurve: Motion.out,
                  child: _splash
                      ? const SplashScreen(key: ValueKey('splash'))
                      : const ShellScreen(key: ValueKey('shell')),
                ),
        ),
      ),
    );
  }
}
