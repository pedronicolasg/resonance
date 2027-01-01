import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/formatters.dart';
import '../../core/lyrics.dart';
import '../../data/models.dart';
import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';

/// Loop Bubble: escolher um trecho da música para repetir e salvar os que
/// quiser. Segue a faixa que estiver tocando.
Future<void> showLoopBubble(BuildContext context) {
  final handler = AppScope.of(context).handler;
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: StreamBuilder<MediaItem?>(
        stream: handler.mediaItem,
        builder: (context, _) {
          final track = handler.currentTrack;
          return track == null
              ? const Padding(
                  padding: EdgeInsets.all(Sp.x6),
                  child: Text('Nada tocando.', style: Type.small),
                )
              : _LoopEditor(key: ValueKey(track.key), track: track);
        },
      ),
    ),
  );
}

/// Rótulo curto de um trecho: `1:02–1:30`.
String loopLabel(LoopRegion r) =>
    '${formatDuration(r.start)}–${formatDuration(r.end)}';

/// Com décimos, para o ajuste fino.
String _precise(Duration d) =>
    '${formatDuration(d)},${d.inMilliseconds % 1000 ~/ 100}';

const _transitions = {
  LoopTransition.none: ('Seco', 'Volta direto ao começo.'),
  LoopTransition.fade: ('Fade', 'Some no fim e volta no começo.'),
  LoopTransition.dip: ('Mergulho', 'Abaixa na emenda, sem ficar mudo.'),
  LoopTransition.pause: ('Pausa', 'Um segundo de respiro antes de repetir.'),
};

const _fades = [
  Duration(milliseconds: 500),
  Duration(seconds: 1),
  Duration(seconds: 2),
];

class _LoopEditor extends StatefulWidget {
  const _LoopEditor({super.key, required this.track});
  final Track track;

  @override
  State<_LoopEditor> createState() => _LoopEditorState();
}

class _LoopEditorState extends State<_LoopEditor> {
  LoopRegion? _region;

  /// Primeiro verso escolhido na letra, esperando o último.
  int? _anchor;
  bool _showVerses = false;

  Duration get _total => widget.track.duration;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_region != null) return;
    final app = AppScope.of(context);
    final active = app.handler.loop.value;
    final position = app.handler.position;
    _region =
        (active?.key == widget.track.key ? active!.region : null) ??
        app.bubblesOf(widget.track.key).firstOrNull?.region.fit(_total) ??
        LoopRegion(
          start: position,
          end: position + const Duration(seconds: 20),
        ).fit(_total);
  }

  bool get _active =>
      AppScope.of(context).handler.loop.value?.key == widget.track.key;

  /// Mostra o novo trecho; com [commit], ele passa a valer.
  void _set(LoopRegion next, {bool commit = true}) {
    setState(() => _region = next.fit(_total));
    if (commit) _commit();
  }

  /// Ajustes valem na hora no loop ligado; as bubbles salvas não mudam.
  void _commit() {
    if (_active) AppScope.of(context).handler.setLoop(_region!);
  }

  Future<void> _toggle() async {
    final app = AppScope.of(context);
    if (_active) {
      app.handler.clearLoop();
      return;
    }
    await app.handler.setLoop(_region!);
    await app.handler.play();
  }

  /// Liga uma bubble salva e já vai para o começo dela.
  Future<void> _apply(SavedBubble bubble) async {
    final handler = AppScope.of(context).handler;
    final region = bubble.region.fit(_total);
    setState(() {
      _region = region;
      _anchor = null;
    });
    handler.clearLoop(resume: false);
    await handler.seek(region.start);
    await handler.setLoop(region);
    await handler.play();
  }

  Future<void> _saveBubble(List<LyricBlock> chorus) async {
    final app = AppScope.of(context);
    final key = widget.track.key;
    final region = _region!;
    final names = {for (final b in app.bubblesOf(key)) b.name};
    var n = names.length + 1;
    while (names.contains('Bubble $n')) {
      n++;
    }
    final isChorus = chorus.any(
      (b) => b.start == region.start && b.end == region.end,
    );
    final name = await showNamePrompt(
      context,
      title: 'Salvar bubble',
      action: 'Salvar',
      initial: isChorus && !names.contains('Refrão') ? 'Refrão' : 'Bubble $n',
    );
    if (name == null) return;
    await app.saveBubbles(key, [
      ...app.bubblesOf(key),
      SavedBubble(name: name, region: region),
    ]);
  }

  /// Renomear, substituir pelo trecho atual ou excluir a bubble [index].
  Future<void> _bubbleAction(String action, int index) async {
    final app = AppScope.of(context);
    final key = widget.track.key;
    final old = app.bubblesOf(key)[index];
    SavedBubble? next;
    switch (action) {
      case 'rename':
        final name = await showNamePrompt(
          context,
          title: 'Renomear bubble',
          action: 'Renomear',
          initial: old.name,
        );
        if (name == null) return;
        next = SavedBubble(name: name, region: old.region);
      case 'replace':
        next = SavedBubble(name: old.name, region: _region!);
      case 'delete':
        final sure = await showConfirm(
          context,
          title: 'Excluir bubble?',
          message: '"${old.name}" será removida desta música.',
          action: 'Excluir',
        );
        if (!sure) return;
    }
    final list = List.of(app.bubblesOf(key));
    if (index >= list.length) return;
    next == null ? list.removeAt(index) : list[index] = next;
    await app.saveBubbles(key, list);
  }

  Duration get _now => AppScope.of(context).handler.position;

  void _markStart() {
    final r = _region!;
    final now = _now;
    _set(r.copyWith(start: now, end: now >= r.end ? now + r.length : r.end));
  }

  void _markEnd() {
    final r = _region!;
    final now = _now;
    var start = r.start;
    if (now <= start) {
      start = now > r.length ? now - r.length : Duration.zero;
    }
    _set(r.copyWith(start: start, end: now));
  }

  void _nudgeStart(Duration by) {
    final r = _region!;
    var start = r.start + by;
    if (start > r.end - LoopRegion.minLength) {
      start = r.end - LoopRegion.minLength;
    }
    _set(r.copyWith(start: start.isNegative ? Duration.zero : start));
  }

  void _nudgeEnd(Duration by) =>
      _set(_region!.copyWith(end: _region!.end + by));

  void _pickVerse(List<LyricLine> lines, int i) {
    Duration endOf(int line) =>
        line + 1 < lines.length ? lines[line + 1].time : _total;
    final first = _anchor;
    final from = first == null ? i : math.min(first, i);
    final to = first == null ? i : math.max(first, i);
    setState(() => _anchor = first == null ? i : null);
    _set(_region!.copyWith(start: lines[from].time, end: endOf(to)));
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final handler = app.handler;
    final lyrics = app.lyricsOf(widget.track);
    final synced = lyrics != null && lyrics.synced ? lyrics : null;
    final chorus = synced == null
        ? const <LyricBlock>[]
        : findChorus(synced, _total);
    return ListenableBuilder(
      listenable: Listenable.merge([app, handler.loop]),
      builder: (context, _) {
        final loop = handler.loop.value;
        final active = loop?.key == widget.track.key ? loop : null;
        final r = _region!;
        final saved = app.bubblesOf(widget.track.key);
        final isSaved = saved.any((b) => b.region == r);
        final editor = SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SheetTitle(
                'Loop Bubble',
                subtitle: widget.track.title,
                trailing: active == null
                    ? null
                    : Text(
                        '${active.laps + 1}ª volta',
                        style: Type.mono.copyWith(color: Tone.accent),
                      ),
              ),
              if (saved.isNotEmpty) _savedList(saved, r),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.x6),
                child: _BubbleTimeline(
                  region: r,
                  total: _total,
                  marks: [for (final l in synced?.lines ?? const []) l.time],
                  laps: active?.laps ?? 0,
                  positionStream: handler.positionStream,
                  onChanged: (next) => _set(next, commit: false),
                  onChangeEnd: _commit,
                  onSeek: handler.seek,
                ),
              ),
              const SizedBox(height: Sp.x3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.x4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _Edge(
                        label: 'Início',
                        time: r.start,
                        onNudge: _nudgeStart,
                        onMark: _markStart,
                      ),
                    ),
                    const SizedBox(width: Sp.x3),
                    Expanded(
                      child: _Edge(
                        label: 'Fim',
                        time: r.end,
                        onNudge: _nudgeEnd,
                        onMark: _markEnd,
                      ),
                    ),
                  ],
                ),
              ),
              if (synced != null) ...[
                const SizedBox(height: Sp.x3),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Sp.x6),
                  child: Wrap(
                    spacing: Sp.x2,
                    runSpacing: Sp.x2,
                    children: [
                      for (final (i, b) in chorus.indexed)
                        FilterPill(
                          icon: Icons.auto_awesome_rounded,
                          label: chorus.length == 1
                              ? 'Refrão'
                              : 'Refrão ${i + 1}',
                          selected: r.start == b.start && r.end == b.end,
                          onChanged: (_) =>
                              _set(r.copyWith(start: b.start, end: b.end)),
                        ),
                      FilterPill(
                        icon: Icons.lyrics_outlined,
                        label: 'Escolher versos',
                        selected: _showVerses,
                        onChanged: (_) => setState(() {
                          _showVerses = !_showVerses;
                          _anchor = null;
                        }),
                      ),
                    ],
                  ),
                ),
                if (_showVerses) _verses(synced.lines, r),
              ],
              const SizedBox(height: Sp.x4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: Sp.x6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Eyebrow('Transição'),
                    const SizedBox(height: Sp.x2),
                    SegmentedTabs(
                      labels: [for (final t in _transitions.values) t.$1],
                      selected: _transitions.keys.toList().indexOf(
                        r.transition,
                      ),
                      onChanged: (i) => _set(
                        r.copyWith(transition: _transitions.keys.elementAt(i)),
                      ),
                    ),
                    const SizedBox(height: Sp.x2),
                    Text(_transitions[r.transition]!.$2, style: Type.small),
                    if (r.transition == LoopTransition.fade ||
                        r.transition == LoopTransition.dip) ...[
                      const SizedBox(height: Sp.x3),
                      SegmentedTabs(
                        labels: const ['0,5 s', '1 s', '2 s'],
                        selected: math.max(0, _fades.indexOf(r.fade)),
                        onChanged: (i) => _set(r.copyWith(fade: _fades[i])),
                      ),
                    ],
                    if (active != null) ...[
                      const SizedBox(height: Sp.x2),
                      AppButton(
                        expand: true,
                        compact: true,
                        style: AppButtonStyle.ghost,
                        icon: Icons.hearing_rounded,
                        label: 'Ouvir a emenda',
                        onPressed: () {
                          final from = r.end - const Duration(seconds: 3);
                          handler.seek(from < r.start ? r.start : from);
                          handler.play();
                        },
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: Sp.x2),
            ],
          ),
        );
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(child: editor),
            Padding(
              padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x3, Sp.x4, Sp.x2),
              child: Row(
                children: [
                  Expanded(
                    child: AppButton(
                      expand: true,
                      style: active == null
                          ? AppButtonStyle.accent
                          : AppButtonStyle.outline,
                      icon: active == null
                          ? Icons.all_inclusive_rounded
                          : Icons.close_rounded,
                      label: active == null ? 'Ativar loop' : 'Desligar loop',
                      onPressed: _toggle,
                    ),
                  ),
                  const SizedBox(width: Sp.x2),
                  Expanded(
                    child: AppButton(
                      expand: true,
                      style: AppButtonStyle.outline,
                      icon: isSaved
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_add_outlined,
                      label: isSaved ? 'Bubble salva' : 'Salvar bubble',
                      onPressed: isSaved ? null : () => _saveBubble(chorus),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// As bubbles desta música: um toque liga.
  Widget _savedList(List<SavedBubble> saved, LoopRegion r) => Padding(
    padding: const EdgeInsets.fromLTRB(Sp.x1, 0, Sp.x1, Sp.x3),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: Sp.x5),
          child: Eyebrow('Suas bubbles'),
        ),
        const SizedBox(height: Sp.x1),
        for (final (i, b) in saved.indexed)
          ActionTile(
            icon: Icons.all_inclusive_rounded,
            label: b.name,
            subtitle:
                '${loopLabel(b.region)} · '
                '${_transitions[b.region.transition]!.$1}',
            selected: b.region == r,
            onTap: () => _apply(b),
            trailing: PopupMenuButton<String>(
              tooltip: 'Opções de ${b.name}',
              icon: const Icon(Icons.more_vert_rounded),
              onSelected: (v) => _bubbleAction(v, i),
              itemBuilder: (_) => [
                menuItem('rename', 'Renomear', Icons.edit_outlined),
                if (b.region != r)
                  menuItem(
                    'replace',
                    'Salvar o trecho atual aqui',
                    Icons.save_outlined,
                  ),
                menuItem('delete', 'Excluir', Icons.delete_outline_rounded),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _verses(List<LyricLine> lines, LoopRegion r) => Padding(
    padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x2, Sp.x4, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Sp.x2),
          child: Text(
            _anchor == null
                ? 'Toque no primeiro verso do trecho.'
                : 'Agora toque no último.',
            style: Type.small,
          ),
        ),
        SizedBox(
          height: 200,
          child: ListView.builder(
            itemCount: lines.length,
            itemBuilder: (context, i) {
              final line = lines[i];
              if (line.text.isEmpty) return const SizedBox.shrink();
              final inside = line.time >= r.start && line.time < r.end;
              return Pressable(
                onTap: () => _pickVerse(lines, i),
                selected: inside,
                scale: 0.99,
                focusRadius: Rad.sm,
                builder: (context, st) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Sp.x2,
                    vertical: 6,
                  ),
                  decoration: ShapeDecoration(
                    color: inside
                        ? Tone.accentSoft(0.16)
                        : (st.hovered ? Tone.white(0.06) : Colors.transparent),
                    shape: RoundedSuperellipseBorder(
                      borderRadius: BorderRadius.circular(Rad.xs),
                    ),
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child: Text(
                          formatDuration(line.time),
                          style: Type.mono,
                        ),
                      ),
                      Expanded(
                        child: Text(
                          line.text,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Type.body.copyWith(
                            color: inside ? Tone.text : Tone.textDim,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ),
  );
}

/// Um dos limites do trecho: horário, ajuste fino e "marcar onde está tocando".
class _Edge extends StatelessWidget {
  const _Edge({
    required this.label,
    required this.time,
    required this.onNudge,
    required this.onMark,
  });
  final String label;
  final Duration time;
  final ValueChanged<Duration> onNudge;
  final VoidCallback onMark;

  static const _step = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) {
    final name = label.toLowerCase();
    return Container(
      padding: const EdgeInsets.all(Sp.x2),
      decoration: ShapeDecoration(
        color: Tone.s2,
        shape: RoundedSuperellipseBorder(
          borderRadius: BorderRadius.circular(Rad.md),
          side: const BorderSide(color: Tone.line),
        ),
      ),
      child: Column(
        children: [
          Eyebrow(label),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconAction(
                dense: true,
                size: 20,
                icon: Icons.remove_rounded,
                tooltip: 'Recuar o $name',
                onPressed: () => onNudge(-_step),
              ),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _precise(time),
                    style: Type.mono.copyWith(color: Tone.text, fontSize: 17),
                  ),
                ),
              ),
              IconAction(
                dense: true,
                size: 20,
                icon: Icons.add_rounded,
                tooltip: 'Avançar o $name',
                onPressed: () => onNudge(_step),
              ),
            ],
          ),
          AppButton(
            expand: true,
            compact: true,
            style: AppButtonStyle.ghost,
            label: 'Marcar aqui',
            onPressed: onMark,
          ),
        ],
      ),
    );
  }
}

enum _Grab { start, end, bubble }

/// A linha do tempo com a bolha: arraste as pontas para redimensionar, o meio
/// para mover; toque fora para levá-la até lá.
class _BubbleTimeline extends StatefulWidget {
  const _BubbleTimeline({
    required this.region,
    required this.total,
    required this.marks,
    required this.laps,
    required this.positionStream,
    required this.onChanged,
    required this.onChangeEnd,
    required this.onSeek,
  });
  final LoopRegion region;
  final Duration total;

  /// Começo de cada verso, como guia.
  final List<Duration> marks;
  final int laps;
  final Stream<Duration> positionStream;
  final ValueChanged<LoopRegion> onChanged;
  final VoidCallback onChangeEnd;
  final ValueChanged<Duration> onSeek;

  @override
  State<_BubbleTimeline> createState() => _BubbleTimelineState();
}

class _BubbleTimelineState extends State<_BubbleTimeline> {
  static const _pad = 12.0; // espaço para as alças nas pontas
  _Grab? _grab;
  double _offset = 0; // do dedo até o começo da bolha, ao mover

  double _x(Duration d, double width) {
    final total = widget.total.inMilliseconds;
    if (total <= 0) return _pad;
    return _pad + (width - _pad * 2) * (d.inMilliseconds / total).clamp(0, 1);
  }

  Duration _time(double x, double width) {
    final span = width - _pad * 2;
    final f = span <= 0 ? 0.0 : ((x - _pad) / span).clamp(0.0, 1.0);
    return widget.total * f;
  }

  /// O trecho com a mesma duração começando em [start], sem sair da música.
  LoopRegion _movedTo(Duration start) {
    final r = widget.region;
    final last = widget.total - r.length;
    var a = start > last ? last : start;
    if (a.isNegative) a = Duration.zero;
    return r.copyWith(start: a, end: a + r.length);
  }

  void _dragStart(double x, double width) {
    final a = _x(widget.region.start, width);
    final b = _x(widget.region.end, width);
    final inside = x > a && x < b;
    final nearest = (x - a).abs() <= (x - b).abs() ? _Grab.start : _Grab.end;
    final reach = math.min((x - a).abs(), (x - b).abs());
    if (reach <= 24 && (!inside || b - a > 56)) {
      _grab = nearest;
    } else {
      _grab = _Grab.bubble;
      _offset = inside ? x - a : (b - a) / 2;
    }
    _dragTo(x, width);
  }

  void _dragTo(double x, double width) {
    final r = widget.region;
    switch (_grab) {
      case _Grab.start:
        final max = r.end - LoopRegion.minLength;
        final t = _time(x, width);
        widget.onChanged(r.copyWith(start: t > max ? max : t));
      case _Grab.end:
        final min = r.start + LoopRegion.minLength;
        final t = _time(x, width);
        widget.onChanged(r.copyWith(end: t < min ? min : t));
      case _Grab.bubble:
        widget.onChanged(_movedTo(_time(x - _offset, width)));
      case null:
        break;
    }
    setState(() {});
  }

  void _dragEnd() {
    setState(() => _grab = null);
    widget.onChangeEnd();
  }

  void _tap(double x, double width) {
    final r = widget.region;
    final t = _time(x, width);
    if (t >= r.start && t < r.end) {
      widget.onSeek(t);
      return;
    }
    widget.onChanged(_movedTo(t - r.length ~/ 2));
    widget.onChangeEnd();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Linha do tempo do loop, de ${loopLabel(widget.region)}',
      child: Column(
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final w = box.maxWidth;
              return MouseRegion(
                cursor: SystemMouseCursors.resizeLeftRight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) => _tap(d.localPosition.dx, w),
                  onHorizontalDragStart: (d) =>
                      _dragStart(d.localPosition.dx, w),
                  onHorizontalDragUpdate: (d) => _dragTo(d.localPosition.dx, w),
                  onHorizontalDragEnd: (_) => _dragEnd(),
                  onHorizontalDragCancel: () => setState(() => _grab = null),
                  // A bolha "estoura" um pouquinho a cada volta.
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey(widget.laps),
                    tween: Tween(begin: widget.laps == 0 ? 0 : 1, end: 0),
                    duration: Motion.of(context, Motion.expand),
                    curve: Motion.out,
                    builder: (context, pop, _) => StreamBuilder<Duration>(
                      stream: widget.positionStream,
                      builder: (context, snap) => CustomPaint(
                        size: Size(w, 84),
                        painter: _BubblePainter(
                          start: _x(widget.region.start, w),
                          end: _x(widget.region.end, w),
                          head: _x(snap.data ?? Duration.zero, w),
                          marks: [for (final m in widget.marks) _x(m, w)],
                          pad: _pad,
                          pop: pop,
                          dragging: _grab != null,
                          label: '${widget.region.length.inSeconds} s',
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(formatDuration(Duration.zero), style: Type.mono),
                Text(formatDuration(widget.total), style: Type.mono),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  _BubblePainter({
    required this.start,
    required this.end,
    required this.head,
    required this.marks,
    required this.pad,
    required this.pop,
    required this.dragging,
    required this.label,
  });
  final double start, end, head, pad, pop;
  final List<double> marks;
  final bool dragging;
  final String label;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final rail = Paint()
      ..color = Tone.white(0.16)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(pad, mid), Offset(size.width - pad, mid), rail);
    for (final x in marks) {
      canvas.drawCircle(
        Offset(x, size.height - 8),
        1.5,
        Paint()..color = Tone.white(0.3),
      );
    }

    final grow = pop * 5 + (dragging ? 3 : 0);
    final bubble = RRect.fromRectAndRadius(
      Rect.fromLTRB(start, mid - 26 - grow, end, mid + 26 + grow),
      Radius.circular(26 + grow),
    );
    canvas.drawRRect(bubble, Paint()..color = Tone.accentSoft(0.2 + pop * 0.2));
    canvas.drawRRect(
      bubble,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = Tone.accent,
    );
    // Brilho de bolha de sabão.
    if (end - start > 30) {
      canvas.drawArc(
        Rect.fromLTWH(start + 6, mid - 20 - grow, 18, 18),
        math.pi,
        math.pi / 2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeCap = StrokeCap.round
          ..color = Tone.white(0.5),
      );
    }

    canvas.drawLine(
      Offset(head, mid - 14),
      Offset(head, mid + 14),
      Paint()
        ..color = Tone.text
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );

    final text = TextPainter(
      text: TextSpan(
        text: label,
        style: Type.mono.copyWith(color: Tone.text, fontSize: 11),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (end - start > text.width + 28) {
      text.paint(canvas, Offset((start + end - text.width) / 2, mid + 8));
    }
    text.dispose();

    // Alças finas: um trecho curto continua parecendo uma bolha.
    for (final x in [start, end]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, mid), width: 7, height: 26),
          const Radius.circular(4),
        ),
        Paint()..color = Tone.text,
      );
    }
  }

  @override
  bool shouldRepaint(_BubblePainter o) =>
      o.start != start ||
      o.end != end ||
      o.head != head ||
      o.pop != pop ||
      o.dragging != dragging ||
      o.marks.length != marks.length;
}
