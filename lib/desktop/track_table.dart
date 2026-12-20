import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kPrimaryButton;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../core/formatters.dart';
import '../design/design.dart';
import '../data/track.dart';
import '../state/app_controller.dart';
import '../state/app_scope.dart';
import '../ui/widgets/media.dart';
import '../ui/widgets/track_sheets.dart';
import 'desktop_dialogs.dart';
import 'desktop_nav.dart';

const _rowHeight = 56.0;
const _indexWidth = 56.0;
const _durationWidth = 72.0;
const _actionsWidth = 88.0;

/// Tabela de músicas do desktop: clique seleciona (Ctrl/Shift para várias), duplo clique
/// toca, botão direito abre o menu, Enter toca, arrastar leva para uma playlist na lateral.
class DesktopTrackTable extends StatefulWidget {
  const DesktopTrackTable({
    super.key,
    required this.tracks,
    this.header,
    this.footer,
    this.sort,
    this.onSort,
    this.onReorder,
    this.removeLabel,
    this.onRemove,
  });

  final List<Track> tracks;

  /// Rola junto com a lista (título da página, botões).
  final Widget? header;
  final Widget? footer;

  /// Ordenação atual e como mudá-la (clicando nos títulos das colunas).
  final SortMode? sort;
  final ValueChanged<SortMode>? onSort;

  /// Habilita reordenar arrastando (playlists). Índices já ajustados.
  final void Function(int oldIndex, int newIndex)? onReorder;

  /// Ação "Remover de …" (playlists) e tecla Delete.
  final String? removeLabel;
  final void Function(Track track)? onRemove;

  @override
  State<DesktopTrackTable> createState() => _DesktopTrackTableState();
}

class _DesktopTrackTableState extends State<DesktopTrackTable> {
  final _scroll = ScrollController();
  final _focus = FocusNode(debugLabel: 'track-table');
  final Set<String> _selected = {};
  int? _anchor;

  @override
  void dispose() {
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(DesktopTrackTable old) {
    super.didUpdateWidget(old);
    final keys = {for (final t in widget.tracks) t.key};
    if (_selected.isNotEmpty && !keys.containsAll(_selected)) {
      _selected.retainAll(keys);
    }
  }

  List<Track> get _picked => [
    for (final t in widget.tracks)
      if (_selected.contains(t.key)) t,
  ];

  void _select(int i, {bool secondary = false}) {
    final t = widget.tracks[i];
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final shift = HardwareKeyboard.instance.isShiftPressed;
    _focus.requestFocus();
    setState(() {
      if (secondary) {
        if (!_selected.contains(t.key)) {
          _selected
            ..clear()
            ..add(t.key);
          _anchor = i;
        }
      } else if (shift && _anchor != null) {
        final a = math.min(_anchor!, i);
        final b = math.max(_anchor!, i);
        if (!ctrl) _selected.clear();
        for (var k = a; k <= b; k++) {
          _selected.add(widget.tracks[k].key);
        }
      } else if (ctrl) {
        _selected.contains(t.key)
            ? _selected.remove(t.key)
            : _selected.add(t.key);
        _anchor = i;
      } else {
        _selected
          ..clear()
          ..add(t.key);
        _anchor = i;
      }
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final ctrl =
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed;
    final app = AppScope.of(context);
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      final picked = _picked;
      if (picked.isEmpty) return KeyEventResult.ignored;
      final i = widget.tracks.indexWhere((t) => t.key == picked.first.key);
      app.playList(widget.tracks, i);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.keyA && ctrl) {
      setState(() => _selected.addAll(widget.tracks.map((t) => t.key)));
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.escape && _selected.isNotEmpty) {
      setState(_selected.clear);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.delete &&
        widget.onRemove != null &&
        _selected.isNotEmpty) {
      for (final t in _picked) {
        widget.onRemove!(t);
      }
      setState(_selected.clear);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final tracks = widget.tracks;
    final app = AppScope.of(context);
    final reorderable = widget.onReorder != null;
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, box) {
          final cols = _Columns.forWidth(box.maxWidth);
          return Column(
            children: [
              AnimatedSize(
                duration: Motion.of(context, Motion.base),
                curve: Motion.out,
                alignment: Alignment.topCenter,
                child: _selected.length > 1
                    ? _SelectionBar(
                        tracks: _picked,
                        total: tracks.length,
                        onSelectAll: () => setState(
                          () => _selected.addAll(tracks.map((t) => t.key)),
                        ),
                        onClose: () => setState(_selected.clear),
                      )
                    : const SizedBox(width: double.infinity),
              ),
              Expanded(
                child: NowPlayingKey(
                  builder: (context, currentKey, playing) {
                    Widget rowAt(int i) {
                      final t = tracks[i];
                      final cur = t.key == currentKey;
                      return _TrackRow(
                        key: ValueKey('${t.key}#$i'),
                        track: t,
                        number: i + 1,
                        columns: cols,
                        isCurrent: cur,
                        isPlaying: cur && playing,
                        selected: _selected.contains(t.key),
                        dragKeys:
                            _selected.contains(t.key) && _selected.length > 1
                            ? [
                                for (final x in tracks)
                                  if (_selected.contains(x.key)) x.key,
                              ]
                            : [t.key],
                        draggable: !reorderable,
                        reorderIndex: reorderable ? i : null,
                        onSelect: () => _select(i),
                        onPlay: () => app.playList(tracks, i),
                        onMenu: (pos) {
                          _select(i, secondary: true);
                          showDesktopTrackMenu(
                            context,
                            pos,
                            _picked,
                            removeLabel: widget.removeLabel,
                            onRemove: widget.onRemove == null
                                ? null
                                : () {
                                    for (final x in _picked) {
                                      widget.onRemove!(x);
                                    }
                                    setState(_selected.clear);
                                  },
                          );
                        },
                        removeLabel: widget.removeLabel,
                        onRemove: widget.onRemove == null
                            ? null
                            : () => widget.onRemove!(t),
                      );
                    }

                    return CustomScrollView(
                      controller: _scroll,
                      slivers: [
                        if (widget.header != null)
                          SliverToBoxAdapter(child: widget.header),
                        SliverPersistentHeader(
                          pinned: true,
                          delegate: _HeaderDelegate(
                            child: _HeaderRow(
                              columns: cols,
                              sort: widget.sort,
                              onSort: widget.onSort,
                            ),
                          ),
                        ),
                        if (reorderable)
                          SliverReorderableList(
                            itemCount: tracks.length,
                            itemExtent: _rowHeight,
                            onReorderItem: widget.onReorder!,
                            itemBuilder: (context, i) => rowAt(i),
                          )
                        else
                          SliverFixedExtentList(
                            itemExtent: _rowHeight,
                            delegate: SliverChildBuilderDelegate(
                              childCount: tracks.length,
                              (context, i) => rowAt(i),
                            ),
                          ),
                        if (widget.footer != null)
                          SliverToBoxAdapter(child: widget.footer),
                        const SliverToBoxAdapter(child: SizedBox(height: 24)),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Quais colunas cabem na largura atual.
class _Columns {
  const _Columns({required this.artist, required this.album});
  final bool artist;
  final bool album;

  factory _Columns.forWidth(double w) =>
      _Columns(artist: w >= 880, album: w >= 620);
}

class _HeaderDelegate extends SliverPersistentHeaderDelegate {
  _HeaderDelegate({required this.child});
  final Widget child;

  @override
  double get minExtent => 36;
  @override
  double get maxExtent => 36;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => child;

  @override
  bool shouldRebuild(_HeaderDelegate old) => true;
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({
    required this.columns,
    required this.sort,
    required this.onSort,
  });
  final _Columns columns;
  final SortMode? sort;
  final ValueChanged<SortMode>? onSort;

  @override
  Widget build(BuildContext context) {
    Widget label(
      String text, {
      SortMode? mode,
      TextAlign align = TextAlign.start,
    }) {
      final active = mode != null && sort == mode;
      final child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              text.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Type.eyebrow.copyWith(
                color: active ? Tone.accent : Tone.textMute,
              ),
              textAlign: align,
            ),
          ),
          if (active)
            const Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: Tone.accent,
            ),
        ],
      );
      if (mode == null || onSort == null) return child;
      return Pressable(
        onTap: () => onSort!(mode),
        scale: 1,
        focusRadius: Rad.xs,
        semanticLabel: 'Ordenar por $text',
        builder: (context, st) =>
            Opacity(opacity: st.hovered && !active ? 0.75 : 1, child: child),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        color: Tone.bg,
        border: Border(bottom: BorderSide(color: Tone.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          const SizedBox(
            width: _indexWidth,
            child: Center(child: Eyebrow('#')),
          ),
          Expanded(
            flex: 5,
            child: Padding(
              padding: const EdgeInsets.only(left: 4),
              child: label('Título', mode: SortMode.title),
            ),
          ),
          if (columns.artist)
            Expanded(flex: 3, child: label('Artista', mode: SortMode.artist)),
          if (columns.album)
            Expanded(flex: 3, child: label('Álbum', mode: SortMode.album)),
          SizedBox(
            width: _durationWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: label('Duração'),
            ),
          ),
          const SizedBox(width: _actionsWidth),
        ],
      ),
    );
  }
}

class _TrackRow extends StatefulWidget {
  const _TrackRow({
    super.key,
    required this.track,
    required this.number,
    required this.columns,
    required this.isCurrent,
    required this.isPlaying,
    required this.selected,
    required this.dragKeys,
    required this.draggable,
    required this.reorderIndex,
    required this.onSelect,
    required this.onPlay,
    required this.onMenu,
    this.removeLabel,
    this.onRemove,
  });

  final Track track;
  final int number;
  final _Columns columns;
  final bool isCurrent;
  final bool isPlaying;
  final bool selected;
  final List<String> dragKeys;
  final bool draggable;
  final int? reorderIndex;
  final VoidCallback onSelect;
  final VoidCallback onPlay;
  final void Function(Offset globalPosition) onMenu;
  final String? removeLabel;
  final VoidCallback? onRemove;

  @override
  State<_TrackRow> createState() => _TrackRowState();
}

class _TrackRowState extends State<_TrackRow> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = DesktopScope.of(context);
    final track = widget.track;
    final cur = widget.isCurrent;
    final bg = widget.selected
        ? Tone.accentSoft(0.12)
        : _hover
        ? Tone.white(0.05)
        : Colors.transparent;
    final titleStyle = Type.title.copyWith(
      fontSize: 14.5,
      color: cur ? Tone.accent : Tone.text,
    );
    final dim = Type.body.copyWith(fontSize: 13.5, color: Tone.textDim);

    Widget link(String text, VoidCallback onTap, TextStyle style) =>
        _HoverLink(text: text, style: style, onTap: onTap);

    Widget indexCell() {
      Widget child;
      if (_hover && !cur) {
        child = IconAction(
          tooltip: 'Reproduzir',
          size: 22,
          dense: true,
          color: Tone.text,
          icon: Icons.play_arrow_rounded,
          onPressed: widget.onPlay,
        );
      } else if (cur) {
        child = PlayingBars(animating: widget.isPlaying, size: 16);
      } else {
        child = Text('${widget.number}', style: Type.mono);
      }
      if (widget.reorderIndex != null) {
        child = ReorderableDragStartListener(
          index: widget.reorderIndex!,
          child: MouseRegion(
            cursor: SystemMouseCursors.grab,
            child: Center(child: child),
          ),
        );
      }
      return SizedBox(
        width: _indexWidth,
        child: Center(child: child),
      );
    }

    Widget row = Container(
      height: _rowHeight,
      margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: ShapeDecoration(
        color: bg,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Rad.sm),
        ),
      ),
      child: Row(
        children: [
          indexCell(),
          Expanded(
            flex: 5,
            child: Row(
              children: [
                CoverArt(track: track, size: 38, radius: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle,
                      ),
                      if (!widget.columns.artist) ...[
                        const SizedBox(height: 2),
                        link(
                          track.artist,
                          () => nav.openArtist(track.artist),
                          Type.small,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (widget.columns.artist)
            Expanded(
              flex: 3,
              child: Align(
                alignment: Alignment.centerLeft,
                child: link(
                  track.artist,
                  () => nav.openArtist(track.artist),
                  dim,
                ),
              ),
            ),
          if (widget.columns.album)
            Expanded(
              flex: 3,
              child: Align(
                alignment: Alignment.centerLeft,
                child: link(track.album, () => nav.openAlbum(track.album), dim),
              ),
            ),
          SizedBox(
            width: _durationWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(formatDuration(track.duration), style: Type.mono),
            ),
          ),
          SizedBox(
            width: _actionsWidth,
            child: ListenableBuilder(
              listenable: app,
              builder: (context, _) {
                final fav = app.isFavorite(track);
                final show = _hover || widget.selected;
                return Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (fav || show)
                      IconAction(
                        tooltip: fav ? 'Remover dos favoritos' : 'Favoritar',
                        size: 20,
                        dense: true,
                        icon: Icons.favorite_border_rounded,
                        selectedIcon: Icons.favorite_rounded,
                        selected: fav,
                        accentWhenSelected: true,
                        onPressed: () => app.toggleFavorite(track),
                      )
                    else
                      const SizedBox(width: 36),
                    if (show)
                      Builder(
                        builder: (context) => IconAction(
                          tooltip: 'Mais ações',
                          size: 20,
                          dense: true,
                          icon: Icons.more_horiz_rounded,
                          onPressed: () {
                            final box =
                                context.findRenderObject()! as RenderBox;
                            widget.onMenu(
                              box.localToGlobal(Offset(0, box.size.height)),
                            );
                          },
                        ),
                      )
                    else
                      const SizedBox(width: 36),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );

    row = Semantics(
      selected: widget.selected || cur,
      label: '${track.title}, ${track.artist}',
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        // Selecionar no toque do mouse (não no "tap" do GestureDetector, que espera o
        // duplo clique terminar e atrasaria a seleção em ~300 ms).
        child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) {
            if (e.kind == PointerDeviceKind.mouse &&
                e.buttons != kPrimaryButton) {
              return;
            }
            widget.onSelect();
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: widget.onPlay,
            onSecondaryTapUp: (d) => widget.onMenu(d.globalPosition),
            child: row,
          ),
        ),
      ),
    );

    if (widget.draggable) {
      final n = widget.dragKeys.length;
      row = Draggable<List<String>>(
        data: widget.dragKeys,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const ShapeDecoration(
              color: Tone.text,
              shape: StadiumBorder(),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.music_note_rounded,
                  size: 18,
                  color: Tone.inverse,
                ),
                const SizedBox(width: 8),
                Text(
                  n == 1 ? track.title : '$n músicas',
                  style: Type.button.copyWith(color: Tone.inverse),
                ),
              ],
            ),
          ),
        ),
        childWhenDragging: Opacity(opacity: 0.45, child: row),
        child: row,
      );
    }
    return row;
  }
}

/// Texto que sublinha ao passar o mouse e leva a outra página ao clicar.
class _HoverLink extends StatefulWidget {
  const _HoverLink({
    required this.text,
    required this.style,
    required this.onTap,
  });
  final String text;
  final TextStyle style;
  final VoidCallback onTap;

  @override
  State<_HoverLink> createState() => _HoverLinkState();
}

class _HoverLinkState extends State<_HoverLink> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: Text(
          widget.text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: widget.style.copyWith(
            decoration: _hover ? TextDecoration.underline : TextDecoration.none,
            decorationColor: widget.style.color,
          ),
        ),
      ),
    );
  }
}

/// Ações em lote para as músicas marcadas.
class _SelectionBar extends StatelessWidget {
  const _SelectionBar({
    required this.tracks,
    required this.total,
    required this.onSelectAll,
    required this.onClose,
  });
  final List<Track> tracks;
  final int total;
  final VoidCallback onSelectAll;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    String plural(int n) => n == 1 ? '1 música' : '$n músicas';
    void next() {
      app.handler.playNextAll(tracks);
      showMessage(context, '${plural(tracks.length)} vão tocar a seguir');
      onClose();
    }

    void queue() {
      app.handler.enqueueAll(tracks);
      showMessage(context, '${plural(tracks.length)} adicionadas à fila');
      onClose();
    }

    Future<void> playlist() async {
      await showAddToPlaylist(context, [for (final t in tracks) t.key]);
      onClose();
    }

    void favorite() {
      app.addFavorites(tracks);
      showMessage(context, '${plural(tracks.length)} nos favoritos');
      onClose();
    }

    return Container(
      height: 52,
      margin: const EdgeInsets.fromLTRB(Sp.x4, Sp.x1, Sp.x4, Sp.x2),
      decoration: ShapeDecoration(
        color: Tone.s3,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Rad.lg),
          side: const BorderSide(color: Tone.lineStrong),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, box) {
          // Com espaço, botões com texto; apertado (painel aberto), só ícones com dica.
          final labels = box.maxWidth >= 1000;
          Widget action(IconData icon, String label, VoidCallback onTap) =>
              labels
              ? AppButton(
                  icon: icon,
                  label: label,
                  compact: true,
                  style: AppButtonStyle.ghost,
                  onPressed: onTap,
                )
              : IconAction(
                  tooltip: label,
                  icon: icon,
                  size: 20,
                  dense: true,
                  color: Tone.text,
                  onPressed: onTap,
                );
          return Row(
            children: [
              Flexible(
                child: Text(
                  '${tracks.length} selecionadas',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.title.copyWith(color: Tone.accent, fontSize: 14),
                ),
              ),
              const SizedBox(width: 8),
              if (labels)
                AppButton(
                  label: 'Selecionar todas',
                  compact: true,
                  style: AppButtonStyle.ghost,
                  onPressed: tracks.length == total ? null : onSelectAll,
                )
              else
                IconAction(
                  tooltip: 'Selecionar todas',
                  icon: Icons.select_all_rounded,
                  size: 20,
                  dense: true,
                  color: Tone.text,
                  onPressed: tracks.length == total ? null : onSelectAll,
                ),
              const Spacer(),
              action(Icons.skip_next_rounded, 'Tocar a seguir', next),
              action(Icons.queue_music_rounded, 'Adicionar à fila', queue),
              action(Icons.playlist_add_rounded, 'Playlist', playlist),
              action(Icons.favorite_border_rounded, 'Favoritar', favorite),
              IconAction(
                tooltip: 'Limpar seleção',
                icon: Icons.close_rounded,
                dense: true,
                color: Tone.text,
                onPressed: onClose,
              ),
            ],
          );
        },
      ),
    );
  }
}
