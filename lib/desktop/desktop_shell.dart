import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart' show DragToResizeArea;

import '../core/platform.dart';
import '../design/design.dart';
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

class _LyricsIntent extends Intent {
  const _LyricsIntent();
}

class _CloseLyricsIntent extends Intent {
  const _CloseLyricsIntent();
}

class _PanelIntent extends Intent {
  const _PanelIntent(this.panel);
  final String panel;
}

/// Ação de atalho que, se [guardText], não age enquanto o usuário digita num campo
/// (senão a barra de espaço e o M deixariam de funcionar na busca).
class _Act<T extends Intent> extends Action<T> {
  _Act(this._fn, {this.guardText = false, this.when});
  final void Function(T intent) _fn;

  /// Se dado, o atalho só vale enquanto for verdadeiro.
  final bool Function()? when;
  final bool guardText;

  @override
  bool isEnabled(T intent) {
    if (when != null && !when!()) return false;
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
      mod(LogicalKeyboardKey.keyL): const _LyricsIntent(),
      const SingleActivator(LogicalKeyboardKey.escape):
          const _CloseLyricsIntent(),
      mod(LogicalKeyboardKey.keyJ): const _PanelIntent('queue'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final nav = _nav!;
    final platform = Theme.of(context).platform;
    final mac = platform == TargetPlatform.macOS;

    Widget content = Scaffold(
      backgroundColor: Tone.bg,
      body: Column(
        children: [
          const DesktopTitleBar(),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => ListenableBuilder(
                listenable: nav,
                builder: (context, _) {
                  // A lateral vira só ícones quando falta espaço para o conteúdo.
                  final panel = nav.panel.isEmpty
                      ? 0.0
                      : DesktopRightPanel.width;
                  final compact =
                      box.maxWidth - DesktopSidebar.defaultWidth - panel < 640;
                  final sideWidth = compact
                      ? DesktopSidebar.compactWidth
                      : DesktopSidebar.defaultWidth;
                  final row = Row(
                    children: [
                      AnimatedContainer(
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.out,
                        width: sideWidth,
                        child: DesktopSidebar(width: sideWidth),
                      ),
                      Expanded(
                        // Só entra (sem sair): a página nova surge por cima, sem
                        // deixar a anterior viva durante a troca.
                        child: Reveal(
                          key: ValueKey(nav.current),
                          dy: 6,
                          duration: Motion.base,
                          child: _page(nav.current),
                        ),
                      ),
                      AnimatedSize(
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.out,
                        alignment: Alignment.centerRight,
                        child: nav.panel.isEmpty
                            ? const SizedBox.shrink()
                            : const DesktopRightPanel(),
                      ),
                    ],
                  );
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      ExcludeFocus(excluding: nav.lyricsExpanded, child: row),
                      AnimatedSwitcher(
                        duration: Motion.of(context, Motion.base),
                        switchInCurve: Motion.out,
                        layoutBuilder: (cur, prev) => Stack(
                          fit: StackFit.expand,
                          children: [...prev, ?cur],
                        ),
                        child: nav.lyricsExpanded
                            ? const DesktopLyricsView()
                            : const SizedBox.shrink(),
                      ),
                    ],
                  );
                },
              ),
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
            _LyricsIntent: _Act<_LyricsIntent>(
              (_) => nav.setLyricsExpanded(!nav.lyricsExpanded),
            ),
            _CloseLyricsIntent: _Act<_CloseLyricsIntent>(
              (_) => nav.setLyricsExpanded(false),
              when: () => nav.lyricsExpanded,
            ),
          },
          child: Focus(autofocus: true, child: content),
        ),
      ),
    );
  }

  Widget _page(DesktopRoute r) => switch (r.page) {
    DesktopPage.home => const DesktopHomeView(key: ValueKey('home')),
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
