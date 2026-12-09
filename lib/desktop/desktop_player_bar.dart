import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/playback_sheets.dart';
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';

/// Barra de reprodução fixa na base da janela.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key});

  static const height = 92.0;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: c.surface,
        border: Border(top: BorderSide(color: c.outline)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: const Row(
        children: [
          Expanded(flex: 3, child: _NowPlayingInfo()),
          Expanded(flex: 4, child: _Center()),
          Expanded(flex: 3, child: _RightControls()),
        ],
      ),
    );
  }
}

class _NowPlayingInfo extends StatelessWidget {
  const _NowPlayingInfo();

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final nav = DesktopScope.of(context);
    final c = context.rt;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, snap) {
        final item = snap.data;
        final track = handler.currentTrack;
        if (item == null || track == null) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Text(
              'Escolha uma música para começar',
              style: context.dimStyle,
            ),
          );
        }
        return Row(
          children: [
            MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () => nav.togglePanel('playing'),
                child: Tooltip(
                  message: 'Tocando agora',
                  child: CoverArt(track: track, size: 60, cut: 12),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.tt.titleSmall!.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => nav.openArtist(track.artist),
                      child: Text(
                        item.artist ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: context.tt.bodySmall,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ListenableBuilder(
              listenable: app,
              builder: (context, _) {
                final fav = app.isFavorite(track);
                return IconButton(
                  tooltip: fav ? 'Remover dos favoritos' : 'Favoritar',
                  icon: Icon(
                    fav
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: fav ? c.text : c.textDim,
                  ),
                  onPressed: () => app.toggleFavorite(track),
                );
              },
            ),
          ],
        );
      },
    );
  }
}

class _Center extends StatelessWidget {
  const _Center();

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          builder: (context, snap) {
            final s = snap.data;
            final has = handler.currentTrack != null;
            final playing = s?.playing ?? false;
            final loading = s?.processingState == AudioProcessingState.loading;
            final shuffle =
                (s?.shuffleMode ?? AudioServiceShuffleMode.none) !=
                AudioServiceShuffleMode.none;
            final repeat = s?.repeatMode ?? AudioServiceRepeatMode.none;
            return Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _Toggle(
                      tip: shuffle ? 'Desativar aleatório' : 'Ativar aleatório',
                      icon: Icons.shuffle_rounded,
                      on: shuffle,
                      onTap: () => handler.setShuffleMode(
                        shuffle
                            ? AudioServiceShuffleMode.none
                            : AudioServiceShuffleMode.all,
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Anterior',
                      iconSize: 28,
                      icon: const Icon(Icons.skip_previous_rounded),
                      onPressed: has ? handler.skipToPrevious : null,
                    ),
                    const SizedBox(width: 6),
                    PlayBlock(
                      size: 46,
                      playing: playing,
                      loading: loading,
                      onPressed: !has
                          ? () {}
                          : (playing ? handler.pause : handler.play),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Próxima',
                      iconSize: 28,
                      icon: const Icon(Icons.skip_next_rounded),
                      onPressed: has ? handler.skipToNext : null,
                    ),
                    const SizedBox(width: 6),
                    _Toggle(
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
                        AudioServiceRepeatMode.none =>
                          AudioServiceRepeatMode.all,
                        AudioServiceRepeatMode.all ||
                        AudioServiceRepeatMode.group =>
                          AudioServiceRepeatMode.one,
                        AudioServiceRepeatMode.one =>
                          AudioServiceRepeatMode.none,
                      }),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                StreamBuilder<MediaItem?>(
                  stream: handler.mediaItem,
                  builder: (context, item) => _SeekRow(
                    key: ValueKey(handler.currentTrack?.key),
                    duration:
                        item.data?.duration ??
                        handler.currentTrack?.duration ??
                        Duration.zero,
                    enabled: has,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Embaralhar e repetir: ativo = ícone cheio + traço inclinado embaixo (como no celular).
class _Toggle extends StatelessWidget {
  const _Toggle({
    required this.tip,
    required this.icon,
    required this.on,
    required this.onTap,
  });
  final String tip;
  final IconData icon;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return Semantics(
      toggled: on,
      child: IconButton(
        tooltip: tip,
        onPressed: onTap,
        icon: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 22, color: on ? c.text : c.textDim),
            const SizedBox(height: 2),
            SizedBox(
              width: 14,
              height: 3,
              child: on ? CustomPaint(painter: _Dash(c.text)) : null,
            ),
          ],
        ),
      ),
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

/// Posição atual, barra de busca e duração.
class _SeekRow extends StatefulWidget {
  const _SeekRow({super.key, required this.duration, required this.enabled});
  final Duration duration;
  final bool enabled;

  @override
  State<_SeekRow> createState() => _SeekRowState();
}

class _SeekRowState extends State<_SeekRow> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    final total = widget.duration.inMilliseconds;
    final can = widget.enabled && total > 0;
    return StreamBuilder<Duration>(
      stream: handler.positionStream,
      builder: (context, snap) {
        final pos = snap.data?.inMilliseconds ?? 0;
        final frac =
            _drag ?? (total <= 0 ? 0.0 : (pos / total).clamp(0.0, 1.0));
        final shown = Duration(milliseconds: (total * frac).round());
        return Row(
          children: [
            SizedBox(
              width: 44,
              child: Text(
                formatDuration(can ? shown : Duration.zero),
                textAlign: TextAlign.end,
                style: context.tt.labelMedium,
              ),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  thumbShape: const _SlantThumb(),
                  overlayShape: SliderComponentShape.noOverlay,
                ),
                child: Slider(
                  semanticFormatterCallback: (v) =>
                      '${formatDuration(Duration(milliseconds: (total * v).round()))} de ${formatDuration(widget.duration)}',
                  value: frac,
                  onChanged: can ? (v) => setState(() => _drag = v) : null,
                  onChangeEnd: can
                      ? (v) {
                          handler.seek(
                            Duration(milliseconds: (total * v).round()),
                          );
                          setState(() => _drag = null);
                        }
                      : null,
                ),
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(
                formatDuration(can ? widget.duration : Duration.zero),
                style: context.tt.labelMedium,
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Marcador da barra: um paralelogramo inclinado, como as barras da logo.
class _SlantThumb extends SliderComponentShape {
  const _SlantThumb();

  static const _w = 9.0;
  static const _h = 16.0;

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) =>
      const Size(_w + 4, _h);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final skew = _h * 0.28;
    final path = Path()
      ..moveTo(center.dx - _w / 2 + skew / 2, center.dy - _h / 2)
      ..lineTo(center.dx + _w / 2 + skew / 2, center.dy - _h / 2)
      ..lineTo(center.dx + _w / 2 - skew / 2, center.dy + _h / 2)
      ..lineTo(center.dx - _w / 2 - skew / 2, center.dy + _h / 2)
      ..close();
    context.canvas.drawPath(
      path,
      Paint()..color = sliderTheme.thumbColor ?? const Color(0xFFFFFFFF),
    );
  }
}

class _RightControls extends StatefulWidget {
  const _RightControls();

  @override
  State<_RightControls> createState() => _RightControlsState();
}

class _RightControlsState extends State<_RightControls> {
  double _beforeMute = 0.6;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final c = context.rt;
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final v = app.volume;
          Widget panelToggle(String id, IconData icon, String tip) {
            final on = nav.panel == id;
            return IconButton(
              tooltip: tip,
              isSelected: on,
              icon: Icon(icon, color: on ? c.text : c.textDim),
              onPressed: () => nav.togglePanel(id),
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              panelToggle('lyrics', Icons.lyrics_outlined, 'Letra'),
              panelToggle(
                'queue',
                Icons.queue_music_rounded,
                'Fila de reprodução',
              ),
              IconButton(
                tooltip: v == 0 ? 'Ativar o som' : 'Silenciar',
                icon: Icon(
                  v == 0
                      ? Icons.volume_off_rounded
                      : (v < 0.5
                            ? Icons.volume_down_rounded
                            : Icons.volume_up_rounded),
                ),
                onPressed: () {
                  if (v == 0) {
                    app.setVolume(_beforeMute);
                  } else {
                    _beforeMute = v;
                    app.setVolume(0);
                  }
                },
              ),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 104),
                  child: SliderTheme(
                    data: SliderTheme.of(context)
                        .copyWith(overlayShape: SliderComponentShape.noOverlay),
                    child: Slider(
                      value: v,
                      label: '${(v * 100).round()}%',
                      semanticFormatterCallback: (x) =>
                          'Volume ${(x * 100).round()}%',
                      onChanged: app.setVolume,
                    ),
                  ),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Mais opções de reprodução',
                icon: const Icon(Icons.more_horiz_rounded),
                onSelected: (v) {
                  switch (v) {
                    case 'sleep':
                      showSleepTimerSheet(context);
                    case 'speed':
                      showSpeedSheet(context);
                    case 'eq':
                      showEqualizerDialog(context);
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'eq', child: Text('Equalizador')),
                  PopupMenuItem(value: 'speed', child: Text('Velocidade')),
                  PopupMenuItem(value: 'sleep', child: Text('Timer de sono')),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
