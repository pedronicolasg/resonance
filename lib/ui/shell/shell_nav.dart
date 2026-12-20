import 'package:material_ui/material_ui.dart';

/// Acesso ao navegador interno do shell. As telas de detalhe (álbum, playlist,
/// fila, edição…) abrem dentro dele, para o player compacto e a navegação
/// inferior continuarem visíveis. Sem shell (testes de uma tela só), cai no
/// navegador mais próximo.
abstract final class ShellNav {
  static GlobalKey<NavigatorState>? _key;

  static void attach(GlobalKey<NavigatorState> key) => _key = key;

  static void detach(GlobalKey<NavigatorState> key) {
    if (_key == key) _key = null;
  }

  /// Abre [route] no navegador do shell, fechando antes o que estiver por cima
  /// dele (player expandido, folhas e diálogos).
  static Future<T?> push<T>(BuildContext context, Route<T> route) {
    final shell = _key?.currentState;
    if (shell == null) return Navigator.of(context).push(route);
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    return shell.push(route);
  }
}
