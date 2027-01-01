import 'package:material_ui/material_ui.dart';

import '../state/app_controller.dart';
import '../sync/phone_sync.dart';
import 'window_host.dart';

enum DesktopPage {
  home,
  songs,
  albums,
  artists,
  album,
  artist,
  auto,
  playlist,
  settings,
}

/// Um destino da área de conteúdo (e, para detalhes, qual item).
@immutable
class DesktopRoute {
  const DesktopRoute(this.page, {this.name, this.auto});

  const DesktopRoute.album(String this.name)
    : page = DesktopPage.album,
      auto = null;
  const DesktopRoute.artist(String this.name)
    : page = DesktopPage.artist,
      auto = null;
  const DesktopRoute.playlist(String id)
    : page = DesktopPage.playlist,
      name = id,
      auto = null;
  const DesktopRoute.autoList(AutoList this.auto)
    : page = DesktopPage.auto,
      name = null;

  static const home = DesktopRoute(DesktopPage.home);
  static const songs = DesktopRoute(DesktopPage.songs);
  static const albums = DesktopRoute(DesktopPage.albums);
  static const artists = DesktopRoute(DesktopPage.artists);
  static const settings = DesktopRoute(DesktopPage.settings);

  final DesktopPage page;

  /// Nome do álbum/artista ou id da playlist.
  final String? name;
  final AutoList? auto;

  @override
  bool operator ==(Object other) =>
      other is DesktopRoute &&
      other.page == page &&
      other.name == name &&
      other.auto == auto;

  @override
  int get hashCode => Object.hash(page, name, auto);
}

/// Histórico de navegação (voltar/avançar) e o painel lateral aberto.
class DesktopNav extends ChangeNotifier {
  DesktopNav({String panel = ''})
    // A antiga aba "Letra" virou parte de "Tocando".
    : _panel = panel == 'lyrics' ? 'playing' : panel;

  /// Campo de busca da biblioteca (Ctrl+F leva o foco para ele).
  final searchFocus = FocusNode(debugLabel: 'busca');

  final List<DesktopRoute> _history = [DesktopRoute.home];
  int _pos = 0;
  String _panel;
  bool _lyricsExpanded = false;

  /// A letra ocupando a área de conteúdo.
  bool get lyricsExpanded => _lyricsExpanded;

  void setLyricsExpanded(bool value) {
    if (value == _lyricsExpanded) return;
    _lyricsExpanded = value;
    notifyListeners();
  }

  DesktopRoute get current => _history[_pos];
  bool get canBack => _pos > 0;
  bool get canForward => _pos < _history.length - 1;

  /// 'queue', 'playing' ou vazio (fechado).
  String get panel => _panel;

  void go(DesktopRoute route) {
    setLyricsExpanded(false);
    if (route == current) return;
    _history
      ..removeRange(_pos + 1, _history.length)
      ..add(route);
    _pos = _history.length - 1;
    notifyListeners();
  }

  void back() {
    if (!canBack) return;
    _lyricsExpanded = false;
    _pos--;
    notifyListeners();
  }

  void forward() {
    if (!canForward) return;
    _lyricsExpanded = false;
    _pos++;
    notifyListeners();
  }

  /// Troca de página sem deixar a página apagada (playlist excluída) no histórico.
  void replaceCurrent(DesktopRoute route) {
    _history[_pos] = route;
    notifyListeners();
  }

  void setPanel(String value) {
    if (value == _panel) return;
    _panel = value;
    notifyListeners();
  }

  /// Abre o painel [value]; se já estiver aberto, fecha.
  void togglePanel(String value) => setPanel(_panel == value ? '' : value);

  @override
  void dispose() {
    searchFocus.dispose();
    super.dispose();
  }

  void openAlbum(String name) => go(DesktopRoute.album(name));
  void openArtist(String name) => go(DesktopRoute.artist(name));
}

class DesktopScope extends InheritedNotifier<DesktopNav> {
  const DesktopScope({
    super.key,
    required DesktopNav nav,
    required this.host,
    this.phoneSync,
    required super.child,
  }) : super(notifier: nav);

  final WindowHost host;
  final PhoneSync? phoneSync;

  static DesktopNav of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<DesktopScope>()!.notifier!;

  static WindowHost hostOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DesktopScope>()!.host;

  static PhoneSync? phoneSyncOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<DesktopScope>()?.phoneSync;
}
