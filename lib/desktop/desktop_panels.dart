import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../design/design.dart';
import '../state/app_scope.dart';
import '../ui/widgets/audio_bars.dart';
import '../ui/widgets/cover_tint.dart';
import '../ui/widgets/lyrics_stage.dart';
import '../ui/widgets/media.dart';
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';

/// Painel à direita: a fila ou o que está tocando (com um trecho da letra).
class DesktopRightPanel extends StatelessWidget {
  const DesktopRightPanel({super.key});

  static const width = 360.0;
  static const _ids = ['queue', 'playing'];

  @override
  Widget build(BuildContext context) {
    final nav = DesktopScope.of(context);
    final panel = nav.panel;
    final index = _ids.indexOf(panel).clamp(0, 1);
    return Container(
      width: width,
      decoration: const BoxDecoration(
        color: Tone.s1,
        border: Border(left: BorderSide(color: Tone.lineSoft)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x3, Sp.x2, Sp.x2, Sp.x2),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedTabs(
                      labels: const ['Fila', 'Tocando'],
                      selected: index,
                      onChanged: (i) => nav.setPanel(_ids[i]),
                    ),
                  ),
                  const SizedBox(width: Sp.x1),
                  IconAction(
                    tooltip: 'Fechar painel',
                    icon: Icons.close_rounded,
                    dense: true,
                    color: Tone.text,
                    onPressed: () => nav.setPanel(''),
                  ),
                ],
              ),
            ),
          ),
          const Divider(),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.base),
              switchInCurve: Motion.out,
              child: KeyedSubtree(
                key: ValueKey(panel),
                child: switch (panel) {
                  'playing' => const _PlayingTab(),
                  _ => const _QueueTab(),
                },
              ),
            ),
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
              compact: true,
              icon: Icons.queue_music_rounded,
              title: 'Fila vazia',
              message: 'Toque duas vezes em uma música para começar. Arraste para reordenar.',
            );
          }
          return ReorderableListView.builder(
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: Sp.x4, top: Sp.x2),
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
              return KeyedSubtree(
                key: ValueKey('${t.key}#$i'),
                child: Pressable(
                  onTap: () => handler.skipToQueueItem(i),
                  scale: 0.99,
                  builder: (context, st) => AnimatedContainer(
                    duration: Motion.of(context, Motion.fast),
                    height: 56,
                    margin: const EdgeInsets.symmetric(horizontal: Sp.x2),
                    padding: const EdgeInsets.only(left: Sp.x2, right: Sp.x1),
                    decoration: ShapeDecoration(
                      color: st.hovered
                          ? Tone.white(0.06)
                          : (isCurrent ? Tone.white(0.04) : Colors.transparent),
                      shape: RoundedSuperellipseBorder(
                        borderRadius: BorderRadius.circular(Rad.sm),
                      ),
                    ),
                    child: Row(
                      children: [
                        CoverArt(
                          track: t,
                          size: 40,
                          radius: 8,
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
                                  fontSize: 14,
                                  color: isCurrent ? Tone.accent : Tone.text,
                                ),
                              ),
                              Text(
                                t.artist,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Type.small.copyWith(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        Text(formatDuration(t.duration), style: Type.mono),
                        IconAction(
                          tooltip: 'Remover da fila',
                          icon: Icons.close_rounded,
                          size: 18,
                          dense: true,
                          onPressed: () => handler.removeQueueItemAt(i),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: SizedBox(
                              width: 28,
                              height: 40,
                              child: Icon(
                                Icons.drag_indicator_rounded,
                                size: 20,
                                color: Tone.textMute,
                              ),
                            ),
                          ),
                        ),
                      ],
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

class _PlayingTab extends StatelessWidget {
  const _PlayingTab();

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
          return const StateMessage(
            compact: true,
            icon: Icons.music_off_outlined,
            title: 'Nada tocando',
            message: 'Escolha uma música na biblioteca.',
          );
        }
        // "Tom da capa" (Ajustes): o painel se veste com as cores da capa.
        final art = item.artUri;
        final coverFile =
            track.coverPath ??
            (art != null && art.scheme == 'file' ? art.toFilePath() : null);
        return ListenableBuilder(
          listenable: app,
          builder: (context, _) => CoverTint(
            path: app.coverColors ? coverFile : null,
            child: ListView(
              padding: const EdgeInsets.all(Sp.x5),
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
                        radius: Rad.lg,
                      ),
                    );
                  },
                ),
                const SizedBox(height: Sp.x5),
                Text(
                  item.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: Type.h2,
                ),
                const SizedBox(height: 6),
                _Link(
                  item.artist ?? '',
                  () => nav.openArtist(track.artist),
                  Type.title.copyWith(
                    color: Tone.textDim,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                _Link(
                  track.album,
                  () => nav.openAlbum(track.album),
                  Type.small.copyWith(fontSize: 14),
                ),
                if (track.year > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('${track.year}', style: Type.mono),
                  ),
                const SizedBox(height: Sp.x4),
                LyricsPeek(
                  track: track,
                  onExpand: () => nav.setLyricsExpanded(true),
                ),
                if (app.visualizer)
                  Padding(
                    padding: const EdgeInsets.only(top: Sp.x5),
                    child: StreamBuilder<bool>(
                      stream: handler.playbackState
                          .map((s) => s.playing)
                          .distinct(),
                      builder: (context, s) =>
                          AudioBars(playing: s.data ?? false, height: 28),
                    ),
                  ),
                const SizedBox(height: Sp.x4),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AppButton(
                      onPressed: () => showEditTrackDialog(context, track),
                      icon: Icons.edit_outlined,
                      label: 'Editar',
                      style: AppButtonStyle.outline,
                      compact: true,
                    ),
                    AppButton(
                      onPressed: () => revealInFolder(track),
                      icon: Icons.folder_open_rounded,
                      label: 'Mostrar na pasta',
                      style: AppButtonStyle.outline,
                      compact: true,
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
  Widget build(BuildContext context) => Pressable(
    onTap: onTap,
    scale: 0.99,
    focusRadius: Rad.xs,
    builder: (context, st) => Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: style.copyWith(
        color: st.hovered ? Tone.text : style.color,
        decoration: st.hovered ? TextDecoration.underline : null,
        decorationColor: Tone.textDim,
      ),
    ),
  );
}

/// A letra maximizada: toma a área entre a barra de título e o player, sobre as
/// cores da capa. Esc ou o botão voltam.
class DesktopLyricsView extends StatefulWidget {
  const DesktopLyricsView({super.key});

  @override
  State<DesktopLyricsView> createState() => _DesktopLyricsViewState();
}

class _DesktopLyricsViewState extends State<DesktopLyricsView> {
  final _focus = FocusNode(debugLabel: 'letra');

  @override
  void initState() {
    super.initState();
    // O foco vem para cá para os atalhos continuarem valendo.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final nav = DesktopScope.of(context);
    void close() => nav.setLyricsExpanded(false);
    return Focus(
      focusNode: _focus,
      child: StreamBuilder<MediaItem?>(
        stream: handler.mediaItem,
        builder: (context, snap) {
          final track = handler.currentTrack;
          if (track == null) {
            return ColoredBox(
              color: Tone.bg,
              child: StateMessage(
                icon: Icons.lyrics_outlined,
                title: 'Nada tocando',
                message: 'A letra aparece aqui quando você tocar uma música.',
                actions: [
                  AppButton(label: 'Voltar', compact: true, onPressed: close),
                ],
              ),
            );
          }
          final art = snap.data?.artUri;
          final cover =
              track.coverPath ??
              (art != null && art.scheme == 'file' ? art.toFilePath() : null);
          return ListenableBuilder(
            listenable: app,
            builder: (context, _) => CoverTint(
              path: app.coverColors ? cover : null,
              child: LyricsStage(track: track, large: true, onCollapse: close),
            ),
          );
        },
      ),
    );
  }
}
