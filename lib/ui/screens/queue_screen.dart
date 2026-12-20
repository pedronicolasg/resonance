import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../widgets/detail_bar.dart';
import '../widgets/media.dart';

void openQueue(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const QueueScreen()));
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return Scaffold(
      appBar: detailBar(context, title: 'Fila de reprodução'),
      body: StreamBuilder<List<MediaItem>>(
        stream: handler.queue,
        builder: (context, _) => StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          builder: (context, ps) {
            final items = handler.model.items;
            final current = handler.model.index;
            final playing = ps.data?.playing ?? false;
            if (items.isEmpty) {
              return const StateMessage(
                icon: Icons.queue_music_rounded,
                title: 'Fila vazia',
                message: 'Toque em uma música da biblioteca para começar. Arraste para reordenar e deslize para remover.',
              );
            }
            return ContentWidth(
              max: 760,
              child: ReorderableListView.builder(
                padding: const EdgeInsets.only(bottom: Sp.x6),
                buildDefaultDragHandles: false,
                header: Padding(
                  padding: const EdgeInsets.fromLTRB(
                    Sp.x5,
                    Sp.x1,
                    Sp.x5,
                    Sp.x3,
                  ),
                  child: Eyebrow(
                    '${items.length} ${items.length == 1 ? 'faixa' : 'faixas'} na fila',
                  ),
                ),
                proxyDecorator: (child, index, anim) => Material(
                  color: Tone.s3,
                  elevation: 0,
                  shape: RoundedSuperellipseBorder(
                    borderRadius: BorderRadius.circular(Rad.md),
                    side: const BorderSide(color: Tone.lineStrong),
                  ),
                  child: child,
                ),
                itemCount: items.length,
                onReorderItem: handler.moveQueueItem,
                itemBuilder: (context, i) {
                  final t = items[i];
                  final isCurrent = i == current;
                  return Dismissible(
                    key: ValueKey('${t.key}#$i'),
                    direction: DismissDirection.endToStart,
                    background: Container(
                      alignment: Alignment.centerRight,
                      padding: const EdgeInsets.only(right: Sp.x6),
                      color: Tone.s4,
                      child: const Icon(Icons.delete_outline_rounded),
                    ),
                    onDismissed: (_) => handler.removeQueueItemAt(i),
                    child: Pressable(
                      onTap: () => handler.skipToQueueItem(i),
                      scale: 0.985,
                      builder: (context, st) => AnimatedContainer(
                        duration: Motion.of(context, Motion.fast),
                        margin: const EdgeInsets.symmetric(
                          horizontal: Sp.x2,
                          vertical: 1,
                        ),
                        padding: const EdgeInsets.only(left: Sp.x2),
                        constraints: const BoxConstraints(minHeight: 62),
                        decoration: ShapeDecoration(
                          color: st.hovered
                              ? Tone.white(0.05)
                              : (isCurrent
                                    ? Tone.white(0.04)
                                    : Colors.transparent),
                          shape: RoundedSuperellipseBorder(
                            borderRadius: BorderRadius.circular(Rad.md),
                          ),
                        ),
                        child: Row(
                          children: [
                            CoverArt(
                              track: t,
                              size: 48,
                              radius: 10,
                              playing: isCurrent ? playing : null,
                            ),
                            const SizedBox(width: Sp.x3),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Type.title.copyWith(
                                      fontSize: 15.5,
                                      color: isCurrent
                                          ? Tone.accent
                                          : Tone.text,
                                    ),
                                  ),
                                  Text(
                                    t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Type.small,
                                  ),
                                ],
                              ),
                            ),
                            Text(formatDuration(t.duration), style: Type.mono),
                            ReorderableDragStartListener(
                              index: i,
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(
                                  Icons.drag_indicator_rounded,
                                  color: Tone.textMute,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}
