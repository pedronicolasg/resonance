import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cover_color.dart';
import '../../core/theme.dart';
import '../../data/track.dart';
import '../../player/resonance_handler.dart';
import '../../state/app_scope.dart';
import '../widgets/audio_bars.dart';
import '../widgets/common.dart';
import '../widgets/lyrics_panel.dart';
import '../widgets/playback_sheets.dart';
import '../widgets/segmented_seek.dart';
import '../widgets/track_sheets.dart';
import 'collection_screen.dart';
import 'equalizer_screen.dart';
import 'queue_screen.dart';

void openNowPlaying(BuildContext context) {
  Navigator.of(context).push(
    PageRouteBuilder<void>(
      transitionDuration: const Duration(milliseconds: 320),
      reverseTransitionDuration: const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => const NowPlayingScreen(),
      transitionsBuilder: (context, anim, _, child) {
        if (MediaQuery.disableAnimationsOf(context)) {
          return FadeTransition(opacity: anim, child: child);
        }
        final curved = CurvedAnimation(
          parent: anim,
          curve: Curves.easeOutQuart,
          reverseCurve: Curves.easeInCubic,
        );
        return SlideTransition(
          position: Tween(
            begin: const Offset(0, 1),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        );
      },
    ),
  );
}

class NowPlayingScreen extends StatefulWidget {
  const NowPlayingScreen({super.key});

  @override
  State<NowPlayingScreen> createState() => _NowPlayingScreenState();
}

class _NowPlayingScreenState extends State<NowPlayingScreen> {
  bool _showLyrics = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, snap) {
        final item = snap.data;
        final track = handler.currentTrack;
        final art = item?.artUri;
        final path =
            track?.coverPath ??
            (art != null && art.scheme == 'file' ? art.toFilePath() : null);
        return ListenableBuilder(
          listenable: app,
          builder: (context, _) => CoverTint(
            path: app.coverColors ? path : null,
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: SafeArea(
                child: item == null || track == null
                    ? _empty(context)
                    : LayoutBuilder(
                        builder: (context, box) {
                          final wide =
                              box.maxWidth >= 720 ||
                              box.maxWidth > box.maxHeight * 1.1;
                          return wide
                              ? _wide(context, item, track)
                              : _portrait(context, item, track);
                        },
                      ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _empty(BuildContext context) => Column(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: IconButton(
          tooltip: 'Fechar',
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      const Expanded(
        child: StateMessage(
          icon: Icons.music_off_outlined,
          title: 'Nada tocando',
          message: 'Escolha uma música na biblioteca.',
        ),
      ),
    ],
  );

  Widget _stage(BuildContext context, Track track) {
    if (_showLyrics) {
      return LyricsPanel(key: ValueKey('lyrics-${track.key}'), track: track);
    }
    return LayoutBuilder(
      builder: (context, box) {
        final side = box.biggest.shortestSide;
        return Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            child: CoverArt(
              key: ValueKey(track.key + (track.coverPath ?? '')),
              track: track,
              size: side,
              cut: side * 0.16,
            ),
          ),
        );
      },
    );
  }

  Widget _info(BuildContext context, MediaItem item, Track track) {
    final app = AppScope.of(context);
    final handler = app.handler;
    return Align(
      alignment: Alignment.centerLeft,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.tt.headlineSmall,
          ),
          const SizedBox(height: 4),
          InkWell(
            onTap: () => openArtist(context, track.artist),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                item.artist ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.tt.titleMedium!.copyWith(
                  color: context.rt.textDim,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
          if (app.visualizer && !_showLyrics)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: StreamBuilder<bool>(
                stream: handler.playbackState.map((s) => s.playing).distinct(),
                builder: (context, s) =>
                    AudioBars(playing: s.data ?? false, height: 26),
              ),
            ),
        ],
      ),
    );
  }

  Widget _seek(BuildContext context, MediaItem item, Track track) {
    final handler = AppScope.of(context).handler;
    return SegmentedSeek(
      key: ValueKey(track.key),
      duration: item.duration ?? track.duration,
      positionStream: handler.positionStream,
      onSeek: handler.seek,
    );
  }

  void _toggleLyrics() => setState(() => _showLyrics = !_showLyrics);

  Widget _portrait(BuildContext context, MediaItem item, Track track) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          _TopBar(
            track: track,
            showLyrics: _showLyrics,
            onToggleLyrics: _toggleLyrics,
          ),
          Expanded(child: _stage(context, track)),
          const SizedBox(height: 20),
          _info(context, item, track),
          const SizedBox(height: 8),
          _seek(context, item, track),
          const SizedBox(height: 4),
          const _Transport(),
          const SizedBox(height: 4),
          _Utilities(trackKey: track.key),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  /// Paisagem, tablet e dobráveis abertos: capa/letra de um lado, controles do outro.
  Widget _wide(BuildContext context, MediaItem item, Track track) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: _stage(context, track),
            ),
          ),
          const SizedBox(width: 32),
          Expanded(
            flex: 5,
            child: Center(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _TopBar(
                      track: track,
                      showLyrics: _showLyrics,
                      onToggleLyrics: _toggleLyrics,
                    ),
                    const SizedBox(height: 8),
                    _info(context, item, track),
                    const SizedBox(height: 8),
                    _seek(context, item, track),
                    const SizedBox(height: 4),
                    const _Transport(),
                    const SizedBox(height: 4),
                    _Utilities(trackKey: track.key),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Fundo que adota um tom da capa (quando "Cores da capa" está ligado).
class CoverTint extends StatefulWidget {
  const CoverTint({super.key, required this.path, required this.child});
  final String? path;
  final Widget child;

  @override
  State<CoverTint> createState() => _CoverTintState();
}

class _CoverTintState extends State<CoverTint> {
  Color? _accent;
  String? _loaded;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CoverTint old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  void _load() {
    final p = widget.path;
    if (p == null) {
      _accent = null;
      _loaded = null;
      return;
    }
    if (p == _loaded) return;
    _loaded = p;
    accentFromFile(p).then((c) {
      if (mounted && widget.path == p) setState(() => _accent = c);
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final accent = widget.path == null ? null : _accent;
    final bg = accent == null
        ? c.bg
        : Color.lerp(c.bg, accent, c.isDark ? 0.24 : 0.2)!;
    return AnimatedContainer(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 500),
      color: bg,
      child: widget.child,
    );
  }
}

/// Fechar, timer de sono, velocidade, letra e menu.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.track,
    required this.showLyrics,
    required this.onToggleLyrics,
  });
  final Track track;
  final bool showLyrics;
  final VoidCallback onToggleLyrics;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final chipStyle = context.tt.labelMedium;
    return Row(
      children: [
        IconButton(
          tooltip: 'Fechar',
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 32),
          onPressed: () => Navigator.of(context).pop(),
        ),
        Expanded(
          child: Wrap(
            spacing: 6,
            children: [
              ValueListenableBuilder<SleepState>(
                valueListenable: handler.sleep,
                builder: (context, s, _) => s.active
                    ? ActionChip(
                        avatar: const Icon(Icons.bedtime_outlined, size: 16),
                        label: SleepCountdown(state: s, style: chipStyle),
                        tooltip: 'Timer de sono',
                        onPressed: () => showSleepTimerSheet(context),
                      )
                    : const SizedBox.shrink(),
              ),
              ListenableBuilder(
                listenable: app,
                builder: (context, _) => (app.speed - 1).abs() > 0.01
                    ? ActionChip(
                        avatar: const Icon(Icons.speed_rounded, size: 16),
                        label: Text(formatSpeed(app.speed), style: chipStyle),
                        tooltip: 'Velocidade',
                        onPressed: () => showSpeedSheet(context),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: showLyrics ? 'Mostrar capa' : 'Mostrar letra',
          isSelected: showLyrics,
          icon: const Icon(Icons.lyrics_outlined),
          selectedIcon: const Icon(Icons.lyrics_rounded),
          onPressed: onToggleLyrics,
        ),
        PopupMenuButton<String>(
          tooltip: 'Mais ações',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) {
            switch (v) {
              case 'sleep':
                showSleepTimerSheet(context);
              case 'speed':
                showSpeedSheet(context);
              case 'eq':
                openEqualizer(context);
              case 'lyrics':
                showLyricsEditor(context, track);
              case 'track':
                showTrackActions(context, track);
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'sleep', child: Text('Timer de sono')),
            PopupMenuItem(value: 'speed', child: Text('Velocidade')),
            PopupMenuItem(value: 'eq', child: Text('Equalizador')),
            PopupMenuItem(value: 'lyrics', child: Text('Editar letra')),
            PopupMenuItem(value: 'track', child: Text('Ações da música')),
          ],
        ),
      ],
    );
  }
}

class _Transport extends StatelessWidget {
  const _Transport();

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snap) {
        final s = snap.data;
        final playing = s?.playing ?? false;
        final loading = s?.processingState == AudioProcessingState.loading;
        return Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Anterior',
              iconSize: 40,
              icon: const Icon(Icons.skip_previous_rounded),
              onPressed: handler.skipToPrevious,
            ),
            const SizedBox(width: 20),
            PlayBlock(
              size: 76,
              playing: playing,
              loading: loading,
              onPressed: playing ? handler.pause : handler.play,
            ),
            const SizedBox(width: 20),
            IconButton(
              tooltip: 'Próxima',
              iconSize: 40,
              icon: const Icon(Icons.skip_next_rounded),
              onPressed: handler.skipToNext,
            ),
          ],
        );
      },
    );
  }
}

/// Embaralhar, repetir, favoritar e fila. Estado ativo = ícone cheio + traço inclinado.
class _Utilities extends StatelessWidget {
  const _Utilities({required this.trackKey});
  final String trackKey;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final c = context.rt;
    return StreamBuilder<PlaybackState>(
      stream: handler.playbackState,
      builder: (context, snap) {
        final s = snap.data;
        final shuffle =
            (s?.shuffleMode ?? AudioServiceShuffleMode.none) !=
            AudioServiceShuffleMode.none;
        final repeat = s?.repeatMode ?? AudioServiceRepeatMode.none;
        Widget toggle({
          required String tip,
          required IconData icon,
          required bool on,
          required VoidCallback onTap,
        }) => Semantics(
          toggled: on,
          child: IconButton(
            tooltip: tip,
            onPressed: onTap,
            icon: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: on ? c.text : c.textDim),
                const SizedBox(height: 3),
                SizedBox(
                  width: 16,
                  height: 3,
                  child: on ? CustomPaint(painter: _Dash(c.text)) : null,
                ),
              ],
            ),
          ),
        );
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            toggle(
              tip: shuffle ? 'Desativar aleatório' : 'Ativar aleatório',
              icon: Icons.shuffle_rounded,
              on: shuffle,
              onTap: () => handler.setShuffleMode(
                shuffle
                    ? AudioServiceShuffleMode.none
                    : AudioServiceShuffleMode.all,
              ),
            ),
            toggle(
              tip: switch (repeat) {
                AudioServiceRepeatMode.none => 'Repetir fila',
                AudioServiceRepeatMode.one => 'Desativar repetição',
                _ => 'Repetir esta música',
              },
              icon: repeat == AudioServiceRepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              on: repeat != AudioServiceRepeatMode.none,
              onTap: () => handler.setRepeatMode(switch (repeat) {
                AudioServiceRepeatMode.none => AudioServiceRepeatMode.all,
                AudioServiceRepeatMode.all ||
                AudioServiceRepeatMode.group => AudioServiceRepeatMode.one,
                AudioServiceRepeatMode.one => AudioServiceRepeatMode.none,
              }),
            ),
            ListenableBuilder(
              listenable: app,
              builder: (context, _) {
                final t = handler.currentTrack;
                final fav = t != null && app.isFavorite(t);
                return toggle(
                  tip: fav ? 'Remover dos favoritos' : 'Favoritar',
                  icon: fav
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  on: fav,
                  onTap: t == null ? () {} : () => app.toggleFavorite(t),
                );
              },
            ),
            toggle(
              tip: 'Fila de reprodução',
              icon: Icons.queue_music_rounded,
              on: false,
              onTap: () => openQueue(context),
            ),
          ],
        );
      },
    );
  }
}

class _Dash extends CustomPainter {
  _Dash(this.color);
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final skew = size.height * 1.2;
    canvas.drawPath(
      Path()
        ..moveTo(skew, 0)
        ..lineTo(size.width, 0)
        ..lineTo(size.width - skew, size.height)
        ..lineTo(0, size.height)
        ..close(),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(_Dash old) => old.color != color;
}
