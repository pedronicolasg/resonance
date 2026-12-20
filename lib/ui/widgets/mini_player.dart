import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../screens/now_playing_screen.dart';
import 'media.dart';

/// Player compacto persistente. Fica sempre visível sobre a navegação inferior
/// (ou, em telas largas, abaixo de todo o conteúdo) e nunca cobre a lista: ele
/// ocupa espaço no layout. Toque abre o player expandido; deslize para os lados
/// para trocar de faixa.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key, this.wide = false});

  /// Tablet e telas largas: mostra também "anterior" e o tempo.
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.x1, Sp.x2, Sp.x2),
      child: StreamBuilder<MediaItem?>(
        stream: handler.mediaItem,
        builder: (context, snap) {
          final item = snap.data;
          final track = handler.currentTrack;
          final has = item != null && track != null;
          return _Shell(
            progress: has
                ? StreamBuilder<Duration>(
                    stream: handler.positionStream,
                    builder: (context, p) {
                      final total = item.duration?.inMilliseconds ?? 0;
                      final v = total == 0
                          ? 0.0
                          : ((p.data?.inMilliseconds ?? 0) / total).clamp(
                              0.0,
                              1.0,
                            );
                      return ProgressHairline(value: v);
                    },
                  )
                : const SizedBox(height: 2),
            onTap: has
                ? () => openNowPlaying(context)
                : (app.tracks.isEmpty
                      ? null
                      : () => app.playAll(app.tracks, shuffle: true)),
            onSwipe: has
                ? (next) =>
                      next ? handler.skipToNext() : handler.skipToPrevious()
                : null,
            semanticLabel: has
                ? 'Tocando ${item.title}, ${item.artist ?? ''}. Abrir player.'
                : 'Nada tocando',
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.x2, Sp.x2, Sp.x2),
              child: Row(
                children: [
                  if (has)
                    Hero(
                      tag: 'np-cover',
                      child: CoverArt(track: track, size: 48, radius: 12),
                    )
                  else
                    const _IdleGlyph(),
                  const SizedBox(width: Sp.x3),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.base),
                      switchInCurve: Motion.out,
                      transitionBuilder: (child, anim) => FadeTransition(
                        opacity: anim,
                        child: SlideTransition(
                          position: Tween(
                            begin: const Offset(0.06, 0),
                            end: Offset.zero,
                          ).animate(anim),
                          child: child,
                        ),
                      ),
                      layoutBuilder: (current, previous) => Stack(
                        alignment: Alignment.centerLeft,
                        children: [...previous, ?current],
                      ),
                      child: Column(
                        key: ValueKey(has ? item.id : 'idle'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            has ? item.title : 'Nada tocando',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Type.title.copyWith(fontSize: 15),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            has
                                ? (item.artist ?? '')
                                : (app.tracks.isEmpty
                                      ? 'Sua biblioteca está vazia'
                                      : 'Toque para ouvir em aleatório'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Type.small,
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (wide && has)
                    IconAction(
                      icon: Icons.skip_previous_rounded,
                      tooltip: 'Anterior',
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        handler.skipToPrevious();
                      },
                    ),
                  StreamBuilder<PlaybackState>(
                    stream: handler.playbackState,
                    builder: (context, s) {
                      final playing = s.data?.playing ?? false;
                      final loading =
                          s.data?.processingState ==
                          AudioProcessingState.loading;
                      return PlayButton(
                        size: 44,
                        playing: playing,
                        loading: loading,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          if (!has) {
                            if (app.tracks.isNotEmpty) {
                              app.playAll(app.tracks, shuffle: true);
                            }
                          } else {
                            playing ? handler.pause() : handler.play();
                          }
                        },
                      );
                    },
                  ),
                  IconAction(
                    icon: Icons.skip_next_rounded,
                    tooltip: 'Próxima',
                    onPressed: has
                        ? () {
                            HapticFeedback.selectionClick();
                            handler.skipToNext();
                          }
                        : null,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _IdleGlyph extends StatelessWidget {
  const _IdleGlyph();

  @override
  Widget build(BuildContext context) => Container(
    width: 48,
    height: 48,
    decoration: ShapeDecoration(
      color: Tone.s3,
      shape: RoundedSuperellipseBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Tone.line),
      ),
    ),
    child: const Icon(Icons.graphic_eq_rounded, color: Tone.textDim, size: 22),
  );
}

class _Shell extends StatelessWidget {
  const _Shell({
    required this.child,
    required this.progress,
    required this.onTap,
    required this.onSwipe,
    required this.semanticLabel,
  });
  final Widget child;
  final Widget progress;
  final VoidCallback? onTap;
  final void Function(bool next)? onSwipe;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedSuperellipseBorder(
      borderRadius: BorderRadius.circular(Rad.lg),
      side: const BorderSide(color: Tone.line),
    );
    return Pressable(
      onTap: onTap,
      semanticLabel: semanticLabel,
      container: true,
      focusRadius: Rad.lg,
      scale: 0.985,
      builder: (context, st) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: onSwipe == null
            ? null
            : (d) {
                final v = d.primaryVelocity ?? 0;
                if (v.abs() < 280) return;
                HapticFeedback.selectionClick();
                onSwipe!(v < 0);
              },
        onVerticalDragEnd: onTap == null
            ? null
            : (d) {
                if ((d.primaryVelocity ?? 0) < -280) onTap!();
              },
        child: DecoratedBox(
          decoration: ShapeDecoration(
            color: st.hovered ? Tone.s3 : Tone.s2,
            shape: shape,
            shadows: const [
              BoxShadow(
                color: Color(0x99000000),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: ClipPath(
            clipper: ShapeBorderClipper(shape: shape),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [child, progress],
            ),
          ),
        ),
      ),
    );
  }
}
