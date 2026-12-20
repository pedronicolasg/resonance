import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import 'media.dart';
import 'selection_bar.dart';
import 'track_sheets.dart';

/// Marcador redondo de seleção: vazio, ou violeta com visto.
class SelectMark extends StatelessWidget {
  const SelectMark({super.key, required this.selected});
  final bool selected;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: Motion.of(context, Motion.fast),
    curve: Motion.out,
    width: 24,
    height: 24,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: selected ? Tone.accent : Colors.transparent,
      border: Border.all(
        color: selected ? Tone.accent : Tone.lineStrong,
        width: 1.5,
      ),
    ),
    child: AnimatedScale(
      scale: selected ? 1 : 0,
      duration: Motion.of(context, Motion.fast),
      curve: Motion.out,
      child: const Icon(Icons.check_rounded, size: 16, color: Tone.onAccent),
    ),
  );
}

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
    this.number,
  });
  final Track track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Modo de seleção: a linha mostra um marcador no lugar do menu.
  final bool selecting;
  final bool selected;

  /// Ação extra "Remover de …" exibida no menu (playlists/favoritos).
  final String? removeLabel;
  final VoidCallback? onRemove;
  final Widget? trailingExtra;

  /// Número da faixa (páginas de álbum): aparece no lugar da capa.
  final int? number;

  @override
  Widget build(BuildContext context) {
    void actions() => showTrackActions(
      context,
      track,
      removeLabel: removeLabel,
      onRemove: onRemove,
    );
    return Semantics(
      selected: selecting ? selected : isCurrent,
      child: Pressable(
        onTap: onTap,
        onLongPress: onLongPress ?? actions,
        onSecondaryTap: actions,
        scale: 0.985,
        builder: (context, st) => AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          margin: const EdgeInsets.symmetric(horizontal: Sp.x2, vertical: 1),
          padding: const EdgeInsets.only(left: Sp.x2),
          constraints: const BoxConstraints(minHeight: 62),
          decoration: ShapeDecoration(
            color: selected
                ? Tone.accentSoft(0.12)
                : (st.hovered
                      ? Tone.white(0.05)
                      : (isCurrent ? Tone.white(0.04) : Colors.transparent)),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(Rad.md),
            ),
          ),
          child: Row(
            children: [
              if (number != null)
                SizedBox(
                  width: 36,
                  child: Center(
                    child: isCurrent
                        ? PlayingBars(animating: isPlaying, size: 16)
                        : Text('$number', style: Type.mono),
                  ),
                )
              else
                CoverArt(
                  track: track,
                  size: 48,
                  radius: 10,
                  playing: isCurrent && !selecting ? isPlaying : null,
                ),
              const SizedBox(width: Sp.x3),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Type.title.copyWith(
                        fontSize: 15.5,
                        color: isCurrent ? Tone.accent : Tone.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Type.small,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Sp.x2),
              Text(formatDuration(track.duration), style: Type.mono),
              if (selecting)
                const SizedBox(width: 12)
              else
                const SizedBox(width: 0),
              if (selecting)
                Padding(
                  padding: const EdgeInsets.only(right: Sp.x3),
                  child: SelectMark(selected: selected),
                )
              else ...[
                ?trailingExtra,
                IconAction(
                  icon: Icons.more_horiz_rounded,
                  tooltip: 'Mais ações',
                  dense: true,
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
    this.bottomPadding = 24,
    this.indexOf,
    this.numbered = false,
  });
  final List<Track> tracks;
  final Widget? header;
  final Widget? footer;
  final double bottomPadding;

  /// Texto cuja primeira letra alimenta o índice A–Z (só com muitas faixas).
  final String Function(Track)? indexOf;

  /// Mostra o número da faixa no lugar da capa (páginas de álbum).
  final bool numbered;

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
                number: widget.numbered
                    ? (t.trackNumber > 0 ? t.trackNumber : i + 1)
                    : null,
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
            duration: Motion.of(context, Motion.base),
            curve: Motion.out,
            alignment: Alignment.topCenter,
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
                      active: _bubble,
                      onPick: (letter) {
                        final i = letters[letter]!;
                        final target = _headerHeight + i * extent;
                        if (_scroll.hasClients) {
                          _scroll.jumpTo(
                            target.clamp(0.0, _scroll.position.maxScrollExtent),
                          );
                        }
                        if (_bubble != letter) {
                          HapticFeedback.selectionClick();
                          setState(() => _bubble = letter);
                        }
                      },
                      onEnd: () => setState(() => _bubble = null),
                    ),
                  ),
                if (_bubble != null)
                  Center(
                    child: Container(
                      width: 76,
                      height: 76,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: Tone.text,
                        shape: RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.circular(Rad.xl),
                        ),
                      ),
                      child: Text(
                        _bubble!,
                        style: Type.h1.copyWith(color: Tone.inverse),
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
    required this.active,
    required this.onPick,
    required this.onEnd,
  });
  final List<String> letters;
  final String? active;
  final ValueChanged<String> onPick;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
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
              width: 26,
              child: Column(
                children: [
                  for (final l in letters)
                    SizedBox(
                      height: slot,
                      child: Center(
                        child: Text(
                          l,
                          style: Type.eyebrow.copyWith(
                            fontSize: 10,
                            color: l == active ? Tone.accent : Tone.textMute,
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
