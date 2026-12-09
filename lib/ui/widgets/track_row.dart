import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';
import 'common.dart';
import 'selection_bar.dart';
import 'track_sheets.dart';

/// Linha de faixa, usada em biblioteca, playlists e favoritos. Toque = tocar;
/// "mais" = ações da faixa; segurar = selecionar várias.
class TrackRow extends StatelessWidget {
  const TrackRow({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
    this.onLongPress,
    this.selecting = false,
    this.selected = false,
    this.removeLabel,
    this.onRemove,
    this.trailingExtra,
  });
  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Modo de seleção: a linha mostra uma caixa de marcação no lugar do menu.
  final bool selecting;
  final bool selected;

  /// Ação extra "Remover de …" exibida no menu (playlists/favoritos).
  final String? removeLabel;
  final VoidCallback? onRemove;
  final Widget? trailingExtra;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    final t = context.tt;
    void actions() => showTrackActions(
      context,
      track,
      removeLabel: removeLabel,
      onRemove: onRemove,
    );
    return Semantics(
      selected: selecting ? selected : isCurrent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress ?? actions,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.only(left: 16, top: 8, bottom: 8),
          color: selected ? c.surfaceHigh : (isCurrent ? c.surface : null),
          child: Row(
            children: [
              CoverArt(
                track: track,
                size: 48,
                cut: 9,
                playing: isCurrent && !selecting ? isPlaying : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.titleMedium!.copyWith(
                        fontWeight: isCurrent
                            ? FontWeight.w800
                            : FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(formatDuration(track.duration), style: t.labelMedium),
              if (selecting)
                SizedBox(
                  width: 48,
                  height: 48,
                  child: Checkbox(value: selected, onChanged: (_) => onTap()),
                )
              else ...[
                ?trailingExtra,
                IconButton(
                  tooltip: 'Mais ações',
                  icon: Icon(Icons.more_vert_rounded, color: c.textDim),
                  onPressed: actions,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lista reutilizável de faixas: marca a faixa atual, permite selecionar várias
/// (segure uma linha) e, com [indexOf], mostra o índice lateral A–Z.
class TrackListView extends StatefulWidget {
  const TrackListView({
    super.key,
    required this.tracks,
    this.header,
    this.footer,
    this.bottomPadding = 16,
    this.indexOf,
  });
  final List<Track> tracks;
  final Widget? header;
  final Widget? footer;
  final double bottomPadding;

  /// Texto cuja primeira letra alimenta o índice A–Z (só com muitas faixas).
  final String Function(Track)? indexOf;

  @override
  State<TrackListView> createState() => _TrackListViewState();
}

class _TrackListViewState extends State<TrackListView> {
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  final Set<String> _selected = {};
  double _headerHeight = 0;
  String? _bubble;

  bool get _selecting => _selected.isNotEmpty;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(TrackListView old) {
    super.didUpdateWidget(old);
    // Faixas que saíram da lista saem da seleção.
    final keys = {for (final t in widget.tracks) t.key};
    if (_selected.isNotEmpty && !keys.containsAll(_selected)) {
      setState(() => _selected.retainAll(keys));
    }
  }

  void _toggle(Track t) {
    setState(
      () => _selected.contains(t.key)
          ? _selected.remove(t.key)
          : _selected.add(t.key),
    );
    HapticFeedback.selectionClick();
  }

  List<Track> get _picked => [
    for (final t in widget.tracks)
      if (_selected.contains(t.key)) t,
  ];

  static String letterOf(String text) {
    final f = foldText(text.trim());
    if (f.isEmpty) return '#';
    final c = f.codeUnitAt(0);
    return c >= 97 && c <= 122 ? f[0].toUpperCase() : '#';
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    final extent = 64.0 * scale.clamp(1.0, 1.6);
    final tracks = widget.tracks;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h = _headerKey.currentContext?.size?.height;
      if (h != null) _headerHeight = h;
    });

    final letters = <String, int>{}; // letra → primeiro índice
    final indexOf = widget.indexOf;
    if (indexOf != null && tracks.length >= 30 && !_selecting) {
      for (var i = 0; i < tracks.length; i++) {
        letters.putIfAbsent(letterOf(indexOf(tracks[i])), () => i);
      }
    }

    final list = NowPlayingKey(
      builder: (context, currentKey, playing) => CustomScrollView(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          if (widget.header != null)
            SliverToBoxAdapter(
              child: KeyedSubtree(key: _headerKey, child: widget.header!),
            ),
          SliverFixedExtentList(
            itemExtent: extent,
            delegate: SliverChildBuilderDelegate(childCount: tracks.length, (
              context,
              i,
            ) {
              final t = tracks[i];
              final cur = t.key == currentKey;
              return TrackRow(
                key: ValueKey(t.key),
                track: t,
                isCurrent: cur,
                isPlaying: cur && playing,
                selecting: _selecting,
                selected: _selected.contains(t.key),
                onTap: () => _selecting ? _toggle(t) : app.playList(tracks, i),
                onLongPress: () => _toggle(t),
              );
            }),
          ),
          if (widget.footer != null) SliverToBoxAdapter(child: widget.footer),
          SliverToBoxAdapter(child: SizedBox(height: widget.bottomPadding)),
        ],
      ),
    );

    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _selecting) setState(_selected.clear);
      },
      child: Column(
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            child: _selecting
                ? SelectionBar(
                    count: _selected.length,
                    total: tracks.length,
                    tracks: _picked,
                    onSelectAll: () => setState(
                      () => _selected
                        ..clear()
                        ..addAll(tracks.map((t) => t.key)),
                    ),
                    onClose: () => setState(_selected.clear),
                  )
                : const SizedBox(width: double.infinity),
          ),
          Expanded(
            child: Stack(
              children: [
                list,
                if (letters.length > 1)
                  Positioned(
                    right: 0,
                    top: 8,
                    bottom: 8,
                    child: _AlphaIndex(
                      letters: letters.keys.toList(),
                      onPick: (letter) {
                        final i = letters[letter]!;
                        final target = _headerHeight + i * extent;
                        if (_scroll.hasClients) {
                          _scroll.jumpTo(
                            target.clamp(0.0, _scroll.position.maxScrollExtent),
                          );
                        }
                        if (_bubble != letter) setState(() => _bubble = letter);
                      },
                      onEnd: () => setState(() => _bubble = null),
                    ),
                  ),
                if (_bubble != null)
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: context.rt.text,
                        shape: context.rt.cut(18),
                      ),
                      child: Text(
                        _bubble!,
                        style: context.tt.headlineMedium!.copyWith(
                          color: context.rt.inverse,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Faixa lateral com as letras presentes na lista; toque/arraste para pular.
class _AlphaIndex extends StatelessWidget {
  const _AlphaIndex({
    required this.letters,
    required this.onPick,
    required this.onEnd,
  });
  final List<String> letters;
  final ValueChanged<String> onPick;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final c = context.rt;
    return LayoutBuilder(
      builder: (context, box) {
        final slot = box.maxHeight / letters.length;
        if (slot < 12) {
          return const SizedBox.shrink(); // sem espaço: some em vez de espremer
        }
        void pick(double dy) {
          final i = (dy / slot).floor().clamp(0, letters.length - 1);
          onPick(letters[i]);
        }

        return ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: (d) => pick(d.localPosition.dy),
            onVerticalDragUpdate: (d) => pick(d.localPosition.dy),
            onVerticalDragEnd: (_) => onEnd(),
            onTapDown: (d) => pick(d.localPosition.dy),
            onTapUp: (_) => onEnd(),
            child: SizedBox(
              width: 24,
              child: Column(
                children: [
                  for (final l in letters)
                    SizedBox(
                      height: slot,
                      child: Center(
                        child: Text(
                          l,
                          style: context.tt.labelSmall!.copyWith(
                            color: c.textDim,
                            fontSize: 10,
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
  }
}
