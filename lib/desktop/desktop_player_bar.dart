import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../design/design.dart';
import '../player/loop_bubble.dart';
import '../state/app_scope.dart';
import '../ui/widgets/loop_sheet.dart';
import '../ui/widgets/media.dart';
import '../ui/widgets/playback_seek.dart';
import '../ui/widgets/playback_sheets.dart';
import '../ui/widgets/transport.dart';
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';

/// Barra de reprodução fixa na base da janela. Fica sempre visível, em qualquer
/// página, e reduz o que mostra (volume, atalhos) quando a janela estreita.
class DesktopPlayerBar extends StatelessWidget {
  const DesktopPlayerBar({super.key});

  static const height = 92.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: const BoxDecoration(
        color: Tone.s1,
        border: Border(top: BorderSide(color: Tone.lineSoft)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Sp.x4),
      child: LayoutBuilder(
        builder: (context, box) {
          final narrow = box.maxWidth < 900;
          return Row(
            children: [
              Expanded(flex: 3, child: _NowPlayingInfo(narrow: narrow)),
              Expanded(flex: narrow ? 5 : 4, child: const _Center()),
              Expanded(flex: 3, child: _RightControls(narrow: narrow)),
            ],
          );
        },
      ),
    );
  }
}

class _NowPlayingInfo extends StatelessWidget {
  const _NowPlayingInfo({required this.narrow});
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final nav = DesktopScope.of(context);
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, snap) {
        final item = snap.data;
        final track = handler.currentTrack;
        if (item == null || track == null) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: ShapeDecoration(
                    color: Tone.s3,
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(Rad.md),
                      side: const BorderSide(color: Tone.line),
                    ),
                  ),
                  child: const Icon(
                    Icons.graphic_eq_rounded,
                    color: Tone.textDim,
                  ),
                ),
                const SizedBox(width: Sp.x3),
                const Flexible(
                  child: Text(
                    'Escolha uma música para começar',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Type.small,
                  ),
                ),
              ],
            ),
          );
        }
        return Row(
          children: [
            Pressable(
              onTap: () => nav.togglePanel('playing'),
              semanticLabel: 'Tocando agora',
              focusRadius: Rad.md,
              scale: 0.96,
              builder: (context, st) => Tooltip(
                message: 'Tocando agora',
                child: AnimatedScale(
                  scale: st.hovered ? 1.04 : 1,
                  duration: Motion.of(context, Motion.base),
                  curve: Motion.out,
                  child: CoverArt(track: track, size: 60, radius: Rad.md),
                ),
              ),
            ),
            const SizedBox(width: Sp.x3),
            Expanded(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.base),
                switchInCurve: Motion.out,
                layoutBuilder: (cur, prev) => Stack(
                  alignment: Alignment.centerLeft,
                  children: [...prev, ?cur],
                ),
                transitionBuilder: (child, anim) => FadeTransition(
                  opacity: anim,
                  child: SlideTransition(
                    position: Tween(
                      begin: const Offset(0, 0.15),
                      end: Offset.zero,
                    ).animate(anim),
                    child: child,
                  ),
                ),
                child: Column(
                  key: ValueKey(track.key),
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Type.title.copyWith(fontSize: 15),
                    ),
                    const SizedBox(height: 2),
                    Pressable(
                      onTap: () => nav.openArtist(track.artist),
                      semanticLabel: 'Ir para o artista ${track.artist}',
                      scale: 1,
                      focusRadius: Rad.xs,
                      builder: (context, st) => Text(
                        item.artist ?? '',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Type.small.copyWith(
                          color: st.hovered ? Tone.text : Tone.textDim,
                          decoration: st.hovered
                              ? TextDecoration.underline
                              : null,
                          decorationColor: Tone.textDim,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (!narrow) FavoriteButton(track: track, dense: true),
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
        constraints: const BoxConstraints(maxWidth: 640),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const TransportRow(
              playSize: 44,
              skipSize: 26,
              gap: 12,
              dense: true,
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
                enabled: handler.currentTrack != null,
              ),
            ),
          ],
        ),
      ),
    );
  }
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
              width: 48,
              child: Text(
                formatDuration(can ? shown : Duration.zero),
                textAlign: TextAlign.end,
                style: Type.mono,
              ),
            ),
            const SizedBox(width: Sp.x2),
            Expanded(
              child: ValueListenableBuilder<ActiveLoop?>(
                valueListenable: handler.loop,
                builder: (context, loop, _) => SeekBar(
                  value: frac,
                  enabled: can,
                  height: 20,
                  range: loopRange(loop?.region, widget.duration),
                  semanticLabel: 'Progresso da música',
                  semanticValue:
                      '${formatDuration(shown)} de ${formatDuration(widget.duration)}',
                  onChanged: (v) => setState(() => _drag = v),
                  onChangeEnd: (v) {
                    handler.seek(Duration(milliseconds: (total * v).round()));
                    setState(() => _drag = null);
                  },
                ),
              ),
            ),
            const SizedBox(width: Sp.x2),
            SizedBox(
              width: 48,
              child: Text(
                formatDuration(can ? widget.duration : Duration.zero),
                style: Type.mono,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _RightControls extends StatefulWidget {
  const _RightControls({required this.narrow});
  final bool narrow;

  @override
  State<_RightControls> createState() => _RightControlsState();
}

class _RightControlsState extends State<_RightControls> {
  double _beforeMute = 0.6;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    return ListenableBuilder(
      listenable: nav,
      builder: (context, _) => ListenableBuilder(
        listenable: app,
        builder: (context, _) {
          final v = app.volume;
          Widget panelToggle(String id, IconData icon, String tip) {
            final on = nav.panel == id;
            return IconAction(
              tooltip: tip,
              dense: true,
              icon: icon,
              selected: on,
              accentWhenSelected: true,
              onPressed: () => nav.togglePanel(id),
            );
          }

          return Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ValueListenableBuilder<ActiveLoop?>(
                valueListenable: app.handler.loop,
                builder: (context, loop, _) => IconAction(
                  tooltip: 'Loop Bubble',
                  dense: true,
                  icon: Icons.all_inclusive_rounded,
                  selected: loop != null,
                  accentWhenSelected: true,
                  onPressed: () => showLoopBubble(context),
                ),
              ),
              IconAction(
                tooltip: 'Letra',
                dense: true,
                icon: Icons.lyrics_outlined,
                selected: nav.lyricsExpanded,
                accentWhenSelected: true,
                onPressed: () => nav.setLyricsExpanded(!nav.lyricsExpanded),
              ),
              panelToggle(
                'queue',
                Icons.queue_music_rounded,
                'Fila de reprodução',
              ),
              IconAction(
                tooltip: v == 0 ? 'Ativar o som' : 'Silenciar',
                dense: true,
                color: Tone.text,
                icon: v == 0
                    ? Icons.volume_off_rounded
                    : (v < 0.5
                          ? Icons.volume_down_rounded
                          : Icons.volume_up_rounded),
                onPressed: () {
                  if (v == 0) {
                    app.setVolume(_beforeMute);
                  } else {
                    _beforeMute = v;
                    app.setVolume(0);
                  }
                },
              ),
              if (!widget.narrow)
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 104),
                    child: SeekBar(
                      value: v,
                      step: 0.05,
                      height: 24,
                      activeColor: Tone.text,
                      semanticLabel: 'Volume',
                      semanticValue: '${(v * 100).round()}%',
                      onChanged: app.setVolume,
                      onChangeEnd: app.setVolume,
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
                itemBuilder: (_) => [
                  menuItem('eq', 'Equalizador', Icons.equalizer_rounded),
                  menuItem('speed', 'Velocidade', Icons.speed_rounded),
                  menuItem('sleep', 'Timer de sono', Icons.bedtime_outlined),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}
