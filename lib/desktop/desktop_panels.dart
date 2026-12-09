import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../ui/screens/now_playing_screen.dart' show CoverTint;
import '../ui/widgets/audio_bars.dart';
import '../ui/widgets/common.dart';
import '../ui/widgets/lyrics_panel.dart';
import '../ui/widgets/playback_sheets.dart';
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';

/// Painel à direita: fila, letra ou o que está tocando.
class DesktopRightPanel extends StatelessWidget {
  const DesktopRightPanel({super.key});

  static const width = 360.0;

  @override
  Widget build(BuildContext context) {
    final nav = DesktopScope.of(context);
    final c = context.rt;
    final panel = nav.panel;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: c.bg,
        border: Border(left: BorderSide(color: c.outline)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 52,
            child: Padding(
              padding: const EdgeInsets.only(left: 12, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                      segments: const [
                        ButtonSegment(value: 'queue', label: Text('Fila')),
                        ButtonSegment(value: 'lyrics', label: Text('Letra')),
                        ButtonSegment(value: 'playing', label: Text('Tocando')),
                      ],
                      selected: {panel},
                      onSelectionChanged: (s) => nav.setPanel(s.first),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fechar painel',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => nav.setPanel(''),
                  ),
                ],
              ),
            ),
          ),
          Container(height: 1, color: c.outline),
          Expanded(
            child: switch (panel) {
              'lyrics' => const _LyricsTab(),
              'playing' => const _PlayingTab(),
              _ => const _QueueTab(),
            },
          ),
        ],
      ),
    );
  }
}

class _QueueTab extends StatelessWidget {
  const _QueueTab();

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    final c = context.rt;
    return StreamBuilder<List<MediaItem>>(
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
              message: 'Toque duas vezes em uma música para começar. Arraste para reordenar.',
            );
          }
          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 16),
            itemCount: items.length,
            onReorderItem: handler.moveQueueItem,
            itemBuilder: (context, i) {
              final t = items[i];
              final isCurrent = i == current;
              return Material(
                key: ValueKey('${t.key}#$i'),
                color: isCurrent ? c.surface : c.bg,
                child: InkWell(
                  onTap: () => handler.skipToQueueItem(i),
                  child: SizedBox(
                    height: 56,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 12, right: 4),
                      child: Row(
                        children: [
                          CoverArt(
                            track: t,
                            size: 40,
                            cut: 8,
                            playing: isCurrent ? playing : null,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: context.tt.titleSmall!.copyWith(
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
                          IconButton(
                            tooltip: 'Remover da fila',
                            iconSize: 18,
                            visualDensity: VisualDensity.compact,
                            icon: Icon(Icons.close_rounded, color: c.textDim),
                            onPressed: () => handler.removeQueueItemAt(i),
                          ),
                          ReorderableDragStartListener(
                            index: i,
                            child: MouseRegion(
                              cursor: SystemMouseCursors.grab,
                              child: SizedBox(
                                width: 32,
                                height: 40,
                                child: Icon(
                                  Icons.drag_handle_rounded,
                                  color: c.textDim,
                                ),
                              ),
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
    );
  }
}

class _LyricsTab extends StatelessWidget {
  const _LyricsTab();

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, _) {
        final track = handler.currentTrack;
        if (track == null) {
          return const StateMessage(
            icon: Icons.lyrics_outlined,
            title: 'Nada tocando',
            message: 'A letra aparece aqui quando você tocar uma música.',
          );
        }
        return Column(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: LyricsPanel(
                  key: ValueKey('lyrics-${track.key}'),
                  track: track,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: () => showLyricsEditor(context, track),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar letra'),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlayingTab extends StatelessWidget {
  const _PlayingTab();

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
          return const StateMessage(
            icon: Icons.music_off_outlined,
            title: 'Nada tocando',
            message: 'Escolha uma música na biblioteca.',
          );
        }
        // "Cores da capa" (Ajustes): o painel ganha um tom tirado da capa, como no celular.
        final art = item.artUri;
        final coverFile =
            track.coverPath ??
            (art != null && art.scheme == 'file' ? art.toFilePath() : null);
        return ListenableBuilder(
          listenable: app,
          builder: (context, _) => CoverTint(
            path: app.coverColors ? coverFile : null,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                LayoutBuilder(
                  builder: (context, box) {
                    // Capa grande, mas sem empurrar os botões para fora de janelas baixas.
                    final side = box.maxWidth.clamp(0.0, 300.0);
                    return Align(
                      alignment: Alignment.center,
                      child: CoverArt(
                        key: ValueKey(track.key + (track.coverPath ?? '')),
                        track: track,
                        size: side,
                        cut: side * 0.14,
                      ),
                    );
                  },
                ),
                const SizedBox(height: 20),
                Text(
                  item.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: context.tt.headlineSmall,
                ),
                const SizedBox(height: 6),
                _Link(
                  item.artist ?? '',
                  () => nav.openArtist(track.artist),
                  context.tt.titleMedium!.copyWith(
                    color: c.textDim,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                _Link(
                  track.album,
                  () => nav.openAlbum(track.album),
                  context.tt.bodyMedium!.copyWith(color: c.textDim),
                ),
                if (track.year > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('${track.year}', style: context.dimStyle),
                  ),
                if (app.visualizer)
                  Padding(
                    padding: const EdgeInsets.only(top: 20),
                    child: StreamBuilder<bool>(
                      stream: handler.playbackState
                          .map((s) => s.playing)
                          .distinct(),
                      builder: (context, s) =>
                          AudioBars(playing: s.data ?? false, height: 28),
                    ),
                  ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => showEditTrackDialog(context, track),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Editar'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => revealInFolder(track),
                      icon: const Icon(Icons.folder_open_rounded, size: 18),
                      label: const Text('Mostrar na pasta'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Link extends StatelessWidget {
  const _Link(this.text, this.onTap, this.style);
  final String text;
  final VoidCallback onTap;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => MouseRegion(
    cursor: SystemMouseCursors.click,
    child: GestureDetector(
      onTap: onTap,
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: style,
      ),
    ),
  );
}
