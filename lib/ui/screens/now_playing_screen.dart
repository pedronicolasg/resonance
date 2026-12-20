import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/cover_color.dart';
import '../../data/track.dart';
import '../../design/design.dart';
import '../../player/resonance_handler.dart';
import '../../state/app_scope.dart';
import '../widgets/audio_bars.dart';
import '../widgets/lyrics_panel.dart';
import '../widgets/media.dart';
import '../widgets/playback_seek.dart';
import '../widgets/playback_sheets.dart';
import '../widgets/track_sheets.dart';
import '../widgets/transport.dart';
import 'collection_screen.dart';
import 'equalizer_screen.dart';
import 'queue_screen.dart';

/// Abre o player expandido sobre tudo. A capa do player compacto voa até aqui
/// (Hero) enquanto a tela sobe; arrastar para baixo fecha.
void openNowPlaying(BuildContext context) {
  Navigator.of(context, rootNavigator: true).push(
    PageRouteBuilder<void>(
      transitionDuration: Motion.expand,
      reverseTransitionDuration: Motion.slow,
      opaque: true,
      pageBuilder: (_, _, _) => const NowPlayingScreen(),
      transitionsBuilder: (context, anim, _, child) {
        if (Motion.reduced(context)) {
          return FadeTransition(opacity: anim, child: child);
        }
        final curved = CurvedAnimation(
          parent: anim,
          curve: Motion.out,
          reverseCurve: Curves.easeInCubic,
        );
        return FadeTransition(
          opacity: CurvedAnimation(parent: anim, curve: const Interval(0, 0.5)),
          child: SlideTransition(
            position: Tween(
              begin: const Offset(0, 0.06),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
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

class _NowPlayingScreenState extends State<NowPlayingScreen>
    with SingleTickerProviderStateMixin {
  bool _showLyrics = false;
  double _drag = 0;
  late final AnimationController _snap = AnimationController(vsync: this)
    ..addListener(() => setState(() => _drag = _snap.value));

  @override
  void dispose() {
    _snap.dispose();
    super.dispose();
  }

  void _dragUpdate(DragUpdateDetails d) {
    _snap.stop();
    setState(() => _drag = (_drag + d.delta.dy).clamp(0.0, 600.0));
  }

  void _dragEnd(DragEndDetails d) {
    if (_drag > 130 || (d.primaryVelocity ?? 0) > 900) {
      Navigator.of(context).maybePop();
      return;
    }
    _snap.value = _drag;
    _snap.animateTo(
      0,
      duration: Motion.of(context, Motion.base),
      curve: Motion.out,
    );
  }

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
              body: Transform.translate(
                offset: Offset(0, _drag),
                child: Opacity(
                  opacity: (1 - _drag / 700).clamp(0.4, 1.0),
                  child: SafeArea(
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
        child: Padding(
          padding: const EdgeInsets.all(Sp.x2),
          child: IconAction(
            tooltip: 'Fechar',
            icon: Icons.keyboard_arrow_down_rounded,
            size: 30,
            color: Tone.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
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
    return AnimatedSwitcher(
      duration: Motion.of(context, Motion.base),
      switchInCurve: Motion.out,
      child: _showLyrics
          ? LyricsPanel(key: ValueKey('lyrics-${track.key}'), track: track)
          : LayoutBuilder(
              key: const ValueKey('cover'),
              builder: (context, box) {
                final side = box.biggest.shortestSide;
                return GestureDetector(
                  onVerticalDragUpdate: _dragUpdate,
                  onVerticalDragEnd: _dragEnd,
                  child: Center(
                    child: Hero(
                      tag: 'np-cover',
                      child: AnimatedSwitcher(
                        duration: Motion.of(context, Motion.slow),
                        switchInCurve: Motion.out,
                        transitionBuilder: (child, anim) => FadeTransition(
                          opacity: anim,
                          child: ScaleTransition(
                            scale: Tween(begin: 0.94, end: 1.0).animate(anim),
                            child: child,
                          ),
                        ),
                        child: DecoratedBox(
                          key: ValueKey(track.key + (track.coverPath ?? '')),
                          position: DecorationPosition.background,
                          decoration: const BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Color(0x80000000),
                                blurRadius: 48,
                                offset: Offset(0, 20),
                              ),
                            ],
                          ),
                          child: CoverArt(
                            track: track,
                            size: side,
                            radius: side * 0.07 + 8,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _info(BuildContext context, MediaItem item, Track track) {
    final app = AppScope.of(context);
    final handler = app.handler;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.base),
                switchInCurve: Motion.out,
                layoutBuilder: (cur, prev) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...prev, ?cur],
                ),
                child: Column(
                  key: ValueKey(track.key),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Type.h1.copyWith(fontSize: 28),
                    ),
                    const SizedBox(height: 4),
                    Pressable(
                      onTap: () => openArtist(context, track.artist),
                      semanticLabel: 'Ir para o artista ${track.artist}',
                      scale: 0.98,
                      focusRadius: Rad.sm,
                      builder: (context, st) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text(
                          item.artist ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Type.title.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w500,
                            color: st.hovered ? Tone.text : Tone.textDim,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            FavoriteButton(track: track),
          ],
        ),
        if (app.visualizer && !_showLyrics)
          Padding(
            padding: const EdgeInsets.only(top: Sp.x2),
            child: StreamBuilder<bool>(
              stream: handler.playbackState.map((s) => s.playing).distinct(),
              builder: (context, s) =>
                  AudioBars(playing: s.data ?? false, height: 24),
            ),
          ),
      ],
    );
  }

  Widget _seek(BuildContext context, MediaItem item, Track track) {
    final handler = AppScope.of(context).handler;
    return PlaybackSeek(
      key: ValueKey(track.key),
      duration: item.duration ?? track.duration,
      positionStream: handler.positionStream,
      onSeek: handler.seek,
    );
  }

  void _toggleLyrics() => setState(() => _showLyrics = !_showLyrics);

  Widget _portrait(BuildContext context, MediaItem item, Track track) {
    final gut = gutterFor(MediaQuery.sizeOf(context).width) + 4;
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: gut),
      child: Column(
        children: [
          _TopBar(track: track),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: Sp.x3),
              child: _stage(context, track),
            ),
          ),
          _info(context, item, track),
          const SizedBox(height: Sp.x2),
          _seek(context, item, track),
          const SizedBox(height: Sp.x2),
          const TransportRow(),
          const SizedBox(height: Sp.x2),
          _Utilities(
            track: track,
            showLyrics: _showLyrics,
            onToggleLyrics: _toggleLyrics,
          ),
          const SizedBox(height: Sp.x2),
        ],
      ),
    );
  }

  /// Paisagem, tablet e dobráveis abertos: capa/letra de um lado, controles do outro.
  Widget _wide(BuildContext context, MediaItem item, Track track) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1200),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.x6),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Sp.x6),
                  child: _stage(context, track),
                ),
              ),
              const SizedBox(width: Sp.x10),
              Expanded(
                flex: 5,
                child: Center(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _TopBar(track: track),
                        const SizedBox(height: Sp.x6),
                        _info(context, item, track),
                        const SizedBox(height: Sp.x3),
                        _seek(context, item, track),
                        const SizedBox(height: Sp.x3),
                        const TransportRow(),
                        const SizedBox(height: Sp.x3),
                        _Utilities(
                          track: track,
                          showLyrics: _showLyrics,
                          onToggleLyrics: _toggleLyrics,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Fundo que acompanha o brilho da capa (quando "Tom da capa" está ligado),
/// sempre em tons de cinza: a interface continua preta e branca.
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
    final accent = widget.path == null ? null : _accent;
    Color bg = Tone.bg;
    if (accent != null) {
      final l = HSLColor.fromColor(accent).lightness;
      final v = (l * 255).round();
      bg = Color.lerp(Tone.bg, Color.fromARGB(255, v, v, v), 0.2)!;
    }
    return AnimatedContainer(
      duration: Motion.of(context, const Duration(milliseconds: 600)),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [bg, Tone.bg],
          stops: const [0, 0.85],
        ),
      ),
      child: widget.child,
    );
  }
}

/// Fechar, contexto da música e menu.
class _TopBar extends StatelessWidget {
  const _TopBar({required this.track});
  final Track track;

  @override
  Widget build(BuildContext context) {
    final dragger = context.findAncestorStateOfType<_NowPlayingScreenState>();
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: dragger?._dragUpdate,
      onVerticalDragEnd: dragger?._dragEnd,
      child: Row(
        children: [
          IconAction(
            tooltip: 'Fechar',
            icon: Icons.keyboard_arrow_down_rounded,
            size: 32,
            color: Tone.text,
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Eyebrow('Tocando agora'),
                const SizedBox(height: 2),
                Text(
                  track.album,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: Type.small.copyWith(color: Tone.text),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Mais ações',
            icon: const Icon(Icons.more_horiz_rounded),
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
            itemBuilder: (_) => [
              menuItem('sleep', 'Timer de sono', Icons.bedtime_outlined),
              menuItem('speed', 'Velocidade', Icons.speed_rounded),
              menuItem('eq', 'Equalizador', Icons.equalizer_rounded),
              menuItem('lyrics', 'Editar letra', Icons.lyrics_outlined),
              menuItem('track', 'Ações da música', Icons.more_horiz_rounded),
            ],
          ),
        ],
      ),
    );
  }
}

/// Letra, timer de sono, velocidade e fila.
class _Utilities extends StatelessWidget {
  const _Utilities({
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
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconAction(
          tooltip: showLyrics ? 'Mostrar capa' : 'Mostrar letra',
          icon: Icons.lyrics_outlined,
          selectedIcon: Icons.lyrics_rounded,
          selected: showLyrics,
          accentWhenSelected: true,
          onPressed: onToggleLyrics,
        ),
        ValueListenableBuilder<SleepState>(
          valueListenable: handler.sleep,
          builder: (context, s, _) => s.active
              ? _StatusPill(
                  icon: Icons.bedtime_outlined,
                  tooltip: 'Timer de sono',
                  onTap: () => showSleepTimerSheet(context),
                  child: SleepCountdown(
                    state: s,
                    style: Type.mono.copyWith(color: Tone.accent),
                  ),
                )
              : IconAction(
                  tooltip: 'Timer de sono',
                  icon: Icons.bedtime_outlined,
                  onPressed: () => showSleepTimerSheet(context),
                ),
        ),
        ListenableBuilder(
          listenable: app,
          builder: (context, _) => (app.speed - 1).abs() > 0.01
              ? _StatusPill(
                  icon: Icons.speed_rounded,
                  tooltip: 'Velocidade',
                  onTap: () => showSpeedSheet(context),
                  child: Text(
                    formatSpeed(app.speed),
                    style: Type.mono.copyWith(color: Tone.accent),
                  ),
                )
              : IconAction(
                  tooltip: 'Velocidade',
                  icon: Icons.speed_rounded,
                  onPressed: () => showSpeedSheet(context),
                ),
        ),
        IconAction(
          tooltip: 'Fila de reprodução',
          icon: Icons.queue_music_rounded,
          onPressed: () => openQueue(context),
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    required this.child,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Pressable(
      onTap: onTap,
      semanticLabel: tooltip,
      focusRadius: Rad.pill,
      scale: 0.95,
      builder: (context, st) => Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: ShapeDecoration(
          color: Tone.accentSoft(st.hovered ? 0.22 : 0.14),
          shape: const StadiumBorder(side: BorderSide(color: Tone.accent)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Tone.accent),
            const SizedBox(width: 6),
            child,
          ],
        ),
      ),
    ),
  );
}
