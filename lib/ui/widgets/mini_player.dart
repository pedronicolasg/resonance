import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../screens/now_playing_screen.dart';
import 'common.dart';

class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    final c = context.rt;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, snap) {
        final item = snap.data;
        final track = handler.currentTrack;
        if (item == null || track == null) return const SizedBox.shrink();
        return Material(
          color: c.surface,
          child: InkWell(
            onTap: () => openNowPlaying(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                StreamBuilder<Duration>(
                  stream: handler.positionStream,
                  builder: (context, p) {
                    final total = item.duration?.inMilliseconds ?? 0;
                    final v = total == 0
                        ? 0.0
                        : ((p.data?.inMilliseconds ?? 0) / total).clamp(
                            0.0,
                            1.0,
                          );
                    return LinearProgressIndicator(
                      value: v,
                      minHeight: 2,
                      color: c.text,
                      backgroundColor: c.outline,
                    );
                  },
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
                  child: Row(
                    children: [
                      CoverArt(track: track, size: 44, cut: 9),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.tt.titleSmall,
                            ),
                            Text(
                              item.artist ?? '',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.tt.bodySmall,
                            ),
                          ],
                        ),
                      ),
                      StreamBuilder<PlaybackState>(
                        stream: handler.playbackState,
                        builder: (context, s) {
                          final playing = s.data?.playing ?? false;
                          final loading =
                              s.data?.processingState ==
                              AudioProcessingState.loading;
                          return PlayBlock(
                            size: 48,
                            playing: playing,
                            loading: loading,
                            onPressed: playing ? handler.pause : handler.play,
                          );
                        },
                      ),
                      IconButton(
                        tooltip: 'Próxima',
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: handler.skipToNext,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
