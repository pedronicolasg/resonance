import 'package:flutter/foundation.dart';

/// O que a interface desktop precisa da janela e do sistema. A implementação real
/// ([DesktopWindowHost]) usa window_manager e a bandeja; os testes usam [NoopWindowHost].
abstract class WindowHost {
  /// macOS mantém os botões nativos (semáforo); Windows e Linux usam os do app.
  bool get nativeControls;

  ValueListenable<bool> get maximized;

  Future<void> minimize();
  Future<void> toggleMaximize();

  /// Fecha a janela: vai para a bandeja ou encerra o app, conforme "Segundo plano" nos Ajustes.
  Future<void> close();
  Future<void> startDragging();
  Future<void> show();

  /// Encerra o app de vez (menu da bandeja, atalho de sair).
  Future<void> quit();

  /// "Iniciar com o sistema" (Windows e Linux).
  bool get startupSupported;
  Future<bool> isStartupEnabled();
  Future<void> setStartup(bool enabled);
}

class NoopWindowHost implements WindowHost {
  final _maximized = ValueNotifier<bool>(false);

  @override
  bool get nativeControls => false;
  @override
  ValueListenable<bool> get maximized => _maximized;
  @override
  Future<void> minimize() async {}
  @override
  Future<void> toggleMaximize() async => _maximized.value = !_maximized.value;
  @override
  Future<void> close() async {}
  @override
  Future<void> startDragging() async {}
  @override
  Future<void> show() async {}
  @override
  Future<void> quit() async {}
  @override
  bool get startupSupported => true;
  bool startup = false;
  @override
  Future<bool> isStartupEnabled() async => startup;
  @override
  Future<void> setStartup(bool enabled) async => startup = enabled;
}
