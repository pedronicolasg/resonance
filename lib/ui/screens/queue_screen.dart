import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';

void openQueue(BuildContext context) {
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => const QueueScreen()));
}

class QueueScreen extends StatelessWidget {
  const QueueScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    final c = context.rt;
    return Scaffold(
      appBar: AppBar(title: const Text('Fila de reprodução')),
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
            return ReorderableListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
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
                    padding: const EdgeInsets.only(right: 24),
                    color: c.danger,
                    child: Icon(Icons.delete_outline_rounded, color: c.inverse),
                  ),
                  onDismissed: (_) => handler.removeQueueItemAt(i),
                  child: Material(
                    color: isCurrent ? c.surface : c.bg,
                    child: InkWell(
                      onTap: () => handler.skipToQueueItem(i),
                      child: Padding(
                        padding: const EdgeInsets.only(
                          left: 16,
                          top: 8,
                          bottom: 8,
                        ),
                        child: Row(
                          children: [
                            CoverArt(
                              track: t,
                              size: 48,
                              cut: 9,
                              playing: isCurrent ? playing : null,
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    t.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.tt.titleMedium!.copyWith(
                                      fontWeight: isCurrent
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    t.artist,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: context.tt.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatDuration(t.duration),
                              style: context.tt.labelMedium,
                            ),
                            ReorderableDragStartListener(
                              index: i,
                              child: const SizedBox(
                                width: 48,
                                height: 48,
                                child: Icon(Icons.drag_handle_rounded),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
