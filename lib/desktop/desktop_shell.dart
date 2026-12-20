import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show DragToResizeArea;

import '../core/platform.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../sync/phone_sync.dart';
import 'desktop_chrome.dart';
import 'desktop_nav.dart';
import 'desktop_panels.dart';
import 'desktop_player_bar.dart';
import 'desktop_settings.dart';
import 'desktop_sidebar.dart';
import 'desktop_views.dart';
import 'window_host.dart';

class _PlayPauseIntent extends Intent {
  const _PlayPauseIntent();
}

class _SkipIntent extends Intent {
  const _SkipIntent({required this.next});
  final bool next;
}

class _VolumeIntent extends Intent {
  const _VolumeIntent(this.delta);
  final double delta;
}

class _MuteIntent extends Intent {
  const _MuteIntent();
}

class _FocusSearchIntent extends Intent {
  const _FocusSearchIntent();
}

class _PanelIntent extends Intent {
  const _PanelIntent(this.panel);
  final String panel;
}

/// Ação de atalho que, se [guardText], não age enquanto o usuário digita num campo
/// (senão a barra de espaço e o M deixariam de funcionar na busca).
class _Act<T extends Intent> extends Action<T> {
  _Act(this._fn, {this.guardText = false});
  final void Function(T intent) _fn;
  final bool guardText;

  @override
  bool isEnabled(T intent) {
    if (!guardText) return true;
    final ctx = FocusManager.instance.primaryFocus?.context;
    return ctx == null ||
        ctx.findAncestorWidgetOfExactType<EditableText>() == null;
  }

  @override
  Object? invoke(T intent) {
    _fn(intent);
    return null;
  }
}

/// Janela principal do app de computador: título, navegação, conteúdo, painel e player.
class DesktopShell extends StatefulWidget {
  const DesktopShell({super.key, required this.host, this.phoneSync});
  final WindowHost host;
  final PhoneSync? phoneSync;

  @override
  State<DesktopShell> createState() => _DesktopShellState();
}

class _DesktopShellState extends State<DesktopShell> {
  DesktopNav? _nav;
  double _beforeMute = 0.6;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_nav == null) {
      final app = AppScope.of(context);
      final nav = DesktopNav(panel: app.prefs.readPanel());
      var last = nav.panel;
      nav.addListener(() {
        if (nav.panel != last) {
          last = nav.panel;
          app.prefs.savePanel(last);
        }
      });
      _nav = nav;
    }
  }

  @override
  void dispose() {
    _nav?.dispose();
    super.dispose();
  }

  Map<ShortcutActivator, Intent> _shortcuts(bool mac) {
    SingleActivator mod(LogicalKeyboardKey k) =>
        SingleActivator(k, control: !mac, meta: mac);
    return {
      const SingleActivator(LogicalKeyboardKey.space): const _PlayPauseIntent(),
      mod(LogicalKeyboardKey.arrowRight): const _SkipIntent(next: true),
      mod(LogicalKeyboardKey.arrowLeft): const _SkipIntent(next: false),
      mod(LogicalKeyboardKey.arrowUp): const _VolumeIntent(0.05),
      mod(LogicalKeyboardKey.arrowDown): const _VolumeIntent(-0.05),
      const SingleActivator(LogicalKeyboardKey.keyM): const _MuteIntent(),
      mod(LogicalKeyboardKey.keyF): const _FocusSearchIntent(),
      mod(LogicalKeyboardKey.keyL): const _PanelIntent('lyrics'),
      mod(LogicalKeyboardKey.keyJ): const _PanelIntent('queue'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final nav = _nav!;
    final c = context.rt;
    final platform = Theme.of(context).platform;
    final mac = platform == TargetPlatform.macOS;

    Widget content = Scaffold(
      backgroundColor: c.bg,
      body: Column(
        children: [
          const DesktopTitleBar(),
          Container(height: 1, color: c.outline),
          Expanded(
            child: Row(
              children: [
                const DesktopSidebar(),
                Container(width: 1, color: c.outline),
                Expanded(
                  child: ListenableBuilder(
                    listenable: nav,
                    builder: (context, _) => _page(nav.current),
                  ),
                ),
                ListenableBuilder(
                  listenable: nav,
                  builder: (context, _) => nav.panel.isEmpty
                      ? const SizedBox.shrink()
                      : const DesktopRightPanel(),
                ),
              ],
            ),
          ),
          const DesktopPlayerBar(),
        ],
      ),
    );

    // No Linux a janela não tem moldura nativa: as bordas redimensionam.
    if (isDesktopPlatform && platform == TargetPlatform.linux) {
      content = DragToResizeArea(child: content);
    }

    return DesktopScope(
      nav: nav,
      host: widget.host,
      phoneSync: widget.phoneSync,
      child: Shortcuts(
        shortcuts: _shortcuts(mac),
        child: Actions(
          actions: {
            _PlayPauseIntent: _Act<_PlayPauseIntent>((_) {
              if (handler.currentTrack == null) return;
              handler.playbackState.value.playing
                  ? handler.pause()
                  : handler.play();
            }, guardText: true),
            _SkipIntent: _Act<_SkipIntent>(
              (i) => i.next ? handler.skipToNext() : handler.skipToPrevious(),
            ),
            _VolumeIntent: _Act<_VolumeIntent>(
              (i) => app.setVolume(app.volume + i.delta),
            ),
            _MuteIntent: _Act<_MuteIntent>((_) {
              if (app.volume == 0) {
                app.setVolume(_beforeMute);
              } else {
                _beforeMute = app.volume;
                app.setVolume(0);
              }
            }, guardText: true),
            _FocusSearchIntent: _Act<_FocusSearchIntent>((_) {
              final p = nav.current.page;
              if (p != DesktopPage.songs &&
                  p != DesktopPage.albums &&
                  p != DesktopPage.artists) {
                nav.go(DesktopRoute.songs);
              }
              WidgetsBinding.instance.addPostFrameCallback(
                (_) => nav.searchFocus.requestFocus(),
              );
            }),
            _PanelIntent: _Act<_PanelIntent>((i) => nav.togglePanel(i.panel)),
          },
          child: Focus(autofocus: true, child: content),
        ),
      ),
    );
  }

  Widget _page(DesktopRoute r) => switch (r.page) {
    DesktopPage.songs => const DesktopSongsView(key: ValueKey('songs')),
    DesktopPage.albums => const DesktopGroupsView(
      key: ValueKey('albums'),
      albums: true,
    ),
    DesktopPage.artists => const DesktopGroupsView(
      key: ValueKey('artists'),
      albums: false,
    ),
    DesktopPage.album => DesktopCollectionView(
      key: ValueKey('album:${r.name}'),
      album: true,
      name: r.name!,
    ),
    DesktopPage.artist => DesktopCollectionView(
      key: ValueKey('artist:${r.name}'),
      album: false,
      name: r.name!,
    ),
    DesktopPage.auto => DesktopPlaylistView(
      key: ValueKey('auto:${r.auto}'),
      auto: r.auto,
    ),
    DesktopPage.playlist => DesktopPlaylistView(
      key: ValueKey('pl:${r.name}'),
      playlistId: r.name,
    ),
    DesktopPage.settings => const DesktopSettingsView(
      key: ValueKey('settings'),
    ),
  };
}
