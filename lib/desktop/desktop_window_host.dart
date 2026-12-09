import 'dart:async';
import 'dart:io';
import 'dart:ui' show Size;

import 'package:flutter/foundation.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../data/preferences_store.dart';
import '../state/app_controller.dart';
import 'window_host.dart';

/// Argumento passado ao iniciar com o sistema: abre direto na bandeja.
const backgroundFlag = '--background';

/// Janela do app de computador: barra de título própria, ícone na bandeja,
/// "segundo plano" ao fechar, instância única e iniciar com o sistema.
class DesktopWindowHost
    with WindowListener, TrayListener
    implements WindowHost {
  DesktopWindowHost._(this._prefs);

  final PreferencesStore _prefs;
  final _maximized = ValueNotifier<bool>(false);
  AppController? _app;
  bool _quitting = false;
  Timer? _saveSize;
  Timer? _trayTimer;
  String _trayKey = '';

  /// Prepara a janela. Com [startHidden] ela nasce escondida (só a bandeja).
  static Future<DesktopWindowHost> init({
    required PreferencesStore prefs,
    bool startHidden = false,
  }) async {
    await windowManager.ensureInitialized();
    final host = DesktopWindowHost._(prefs);
    final saved = prefs.readWindowSize();
    final options = WindowOptions(
      size: saved ?? const Size(1280, 800),
      minimumSize: const Size(960, 600),
      center: true,
      title: 'RESONANCE',
      titleBarStyle: TitleBarStyle.hidden,
      windowButtonVisibility:
          Platform.isMacOS, // macOS mantém o semáforo nativo
    );
    await windowManager.waitUntilReadyToShow(options, () async {
      if (!startHidden) {
        await windowManager.show();
        await windowManager.focus();
      }
    });
    await windowManager.setPreventClose(true);
    windowManager.addListener(host);
    host._maximized.value = await windowManager.isMaximized();

    if (Platform.isWindows || Platform.isLinux) {
      LaunchAtStartup.instance.setup(
        appName: 'RESONANCE',
        appPath: Platform.resolvedExecutable,
        args: const [backgroundFlag],
      );
    }
    return host;
  }

  /// Liga o ícone da bandeja ao estado de reprodução. Depois do controlador criado.
  Future<void> attach(AppController app) async {
    _app = app;
    try {
      await trayManager.setIcon(
        Platform.isWindows ? 'assets/tray.ico' : 'assets/tray.png',
        isTemplate: Platform.isMacOS,
      );
      trayManager.addListener(this);
      await _refreshTray();
      app.handler.mediaItem.listen((_) => _scheduleTray());
      app.handler.playbackState
          .map((s) => s.playing)
          .distinct()
          .listen((_) => _scheduleTray());
    } catch (e) {
      debugPrint('RESONANCE: bandeja indisponível ($e)');
    }
  }

  void _scheduleTray() {
    _trayTimer?.cancel();
    _trayTimer = Timer(
      const Duration(milliseconds: 150),
      () => unawaited(_refreshTray()),
    );
  }

  Future<void> _refreshTray() async {
    final handler = _app?.handler;
    if (handler == null) return;
    final item = handler.mediaItem.value;
    final playing = handler.playbackState.value.playing;
    final key = '${item?.id}|$playing';
    if (key == _trayKey) return;
    _trayKey = key;
    final hasTrack = item != null;
    await trayManager.setToolTip(
      hasTrack ? '${item.title} · ${item.artist ?? ''}' : 'RESONANCE',
    );
    await trayManager.setContextMenu(
      Menu(
        items: [
          MenuItem(key: 'show', label: 'Abrir RESONANCE'),
          MenuItem.separator(),
          MenuItem(
            key: 'toggle',
            label: playing ? 'Pausar' : 'Reproduzir',
            disabled: !hasTrack,
          ),
          MenuItem(key: 'previous', label: 'Anterior', disabled: !hasTrack),
          MenuItem(key: 'next', label: 'Próxima', disabled: !hasTrack),
          MenuItem.separator(),
          MenuItem(key: 'quit', label: 'Sair'),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ WindowHost

  @override
  bool get nativeControls => Platform.isMacOS;

  @override
  ValueListenable<bool> get maximized => _maximized;

  @override
  Future<void> minimize() => windowManager.minimize();

  @override
  Future<void> toggleMaximize() async {
    if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  }

  @override
  Future<void> close() => windowManager.close();

  @override
  Future<void> startDragging() => windowManager.startDragging();

  @override
  Future<void> show() async {
    if (await windowManager.isMinimized()) await windowManager.restore();
    await windowManager.show();
    await windowManager.focus();
  }

  @override
  Future<void> quit() async {
    if (_quitting) return;
    _quitting = true;
    // Não deixa yt-dlp/FFmpeg rodando depois que o app fecha.
    await _app?.downloads?.cancel();
    // Garante o fim do processo mesmo se algum passo travar.
    Timer(const Duration(seconds: 3), () => exit(0));
    try {
      await _app?.handler.stop();
    } catch (_) {}
    try {
      await trayManager.destroy();
    } catch (_) {}
    try {
      await windowManager.setPreventClose(false);
      await windowManager.destroy();
    } catch (_) {
      exit(0);
    }
  }

  @override
  bool get startupSupported => Platform.isWindows || Platform.isLinux;

  @override
  Future<bool> isStartupEnabled() async {
    if (!startupSupported) return false;
    try {
      return await LaunchAtStartup.instance.isEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> setStartup(bool enabled) async {
    if (!startupSupported) return;
    if (enabled) {
      await LaunchAtStartup.instance.enable();
    } else {
      await LaunchAtStartup.instance.disable();
    }
  }

  // ------------------------------------------------------- WindowListener

  @override
  void onWindowClose() {
    // Segundo plano ligado: o app continua tocando pela bandeja. Desligado: encerra.
    final background = _app?.keepPlaying ?? true;
    if (background && !_quitting) {
      unawaited(windowManager.hide());
    } else {
      unawaited(quit());
    }
  }

  @override
  void onWindowMaximize() => _maximized.value = true;

  @override
  void onWindowUnmaximize() => _maximized.value = false;

  @override
  void onWindowResized() {
    _saveSize?.cancel();
    _saveSize = Timer(const Duration(milliseconds: 600), () async {
      if (_maximized.value || await windowManager.isMinimized()) return;
      await _prefs.saveWindowSize(await windowManager.getSize());
    });
  }

  // ---------------------------------------------------------- TrayListener

  @override
  void onTrayIconMouseDown() => unawaited(show());

  @override
  void onTrayIconRightMouseDown() => unawaited(trayManager.popUpContextMenu());

  @override
  void onTrayMenuItemClick(MenuItem menuItem) {
    final handler = _app?.handler;
    switch (menuItem.key) {
      case 'show':
        unawaited(show());
      case 'toggle':
        if (handler == null) return;
        handler.playbackState.value.playing ? handler.pause() : handler.play();
      case 'previous':
        handler?.skipToPrevious();
      case 'next':
        handler?.skipToNext();
      case 'quit':
        unawaited(quit());
    }
  }
}

/// Só uma janela do RESONANCE por vez: abrir de novo traz a que já existe.
class SingleInstance {
  static const _port = 47615;
  static ServerSocket? _server;

  /// Verdadeiro se esta é a instância principal; falso se já existe outra
  /// (que foi avisada para aparecer) e este processo deve sair.
  static Future<bool> claim(void Function() onActivate) async {
    try {
      final server = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        _port,
      );
      _server = server;
      server.listen((socket) {
        socket.listen(
          (_) => onActivate(),
          onError: (_) {},
          onDone: socket.destroy,
        );
      });
      return true;
    } on SocketException {
      try {
        final socket = await Socket.connect(
          InternetAddress.loopbackIPv4,
          _port,
          timeout: const Duration(seconds: 1),
        );
        socket.write('show');
        await socket.flush();
        await socket.close();
        return false;
      } catch (_) {
        return true; // porta ocupada por outro programa: segue como principal
      }
    }
  }

  static Future<void> release() async => _server?.close();
}
