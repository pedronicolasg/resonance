import 'package:material_ui/material_ui.dart';

import '../../core/lyrics.dart';
import '../../core/theme.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';
import 'playback_sheets.dart';

/// Letra da faixa atual. Sincronizada (LRC): destaca a linha da vez e acompanha;
/// toque numa linha para ir até ali. Sem letra: convida a importar ou colar.
class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.track});
  final Track track;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.rt;
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final lyrics = app.lyricsOf(track);
        if (lyrics == null || lyrics.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.lyrics_outlined, size: 36, color: c.textDim),
                  const SizedBox(height: 12),
                  Text(
                    'Sem letra para esta música',
                    style: context.tt.titleMedium,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Importe um arquivo .lrc ou cole o texto. A letra fica salva só neste aparelho.',
                    textAlign: TextAlign.center,
                    style: context.tt.bodySmall,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () => showLyricsEditor(context, track),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Adicionar letra'),
                  ),
                ],
              ),
            ),
          );
        }
        return Stack(
          children: [
            lyrics.synced
                ? _SyncedLyrics(lyrics: lyrics)
                : _PlainLyrics(lyrics: lyrics),
            Positioned(
              right: 0,
              bottom: 0,
              child: IconButton.filledTonal(
                tooltip: 'Editar letra',
                icon: const Icon(Icons.edit_outlined),
                onPressed: () => showLyricsEditor(context, track),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlainLyrics extends StatelessWidget {
  const _PlainLyrics({required this.lyrics});
  final Lyrics lyrics;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 64),
      child: SizedBox(
        width: double.infinity,
        child: SelectableText(
          lyrics.lines.map((l) => l.text).join('\n'),
          style: context.tt.titleMedium!.copyWith(
            height: 1.6,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}

class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.lyrics});
  final Lyrics lyrics;

  @override
  State<_SyncedLyrics> createState() => _SyncedLyricsState();
}

class _SyncedLyricsState extends State<_SyncedLyrics> {
  late List<GlobalKey> _keys = [
    for (final _ in widget.lyrics.lines) GlobalKey(),
  ];
  int _active = -2;

  @override
  void didUpdateWidget(_SyncedLyrics old) {
    super.didUpdateWidget(old);
    if (old.lyrics != widget.lyrics) {
      _keys = [for (final _ in widget.lyrics.lines) GlobalKey()];
      _active = -2;
    }
  }

  void _follow(int index) {
    if (index == _active) return;
    _active = index;
    if (index < 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = index < _keys.length ? _keys[index].currentContext : null;
      if (ctx == null || !mounted) return;
      final reduce = MediaQuery.disableAnimationsOf(context);
      Scrollable.ensureVisible(
        ctx,
        alignment: 0.4,
        duration: reduce ? Duration.zero : const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final handler = AppScope.of(context).handler;
    final c = context.rt;
    final lines = widget.lyrics.lines;
    return StreamBuilder<Duration>(
      stream: handler.positionStream,
      builder: (context, snap) {
        final active = widget.lyrics.activeIndex(snap.data ?? Duration.zero);
        _follow(active);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(4, 48, 4, 96),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < lines.length; i++)
                InkWell(
                  key: _keys[i],
                  onTap: () => handler.seek(lines[i].time),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: AnimatedDefaultTextStyle(
                      duration: const Duration(milliseconds: 200),
                      style: context.tt.titleLarge!.copyWith(
                        fontWeight: i == active
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: i == active ? c.text : c.textDim,
                      ),
                      child: Text(lines[i].text.isEmpty ? '·' : lines[i].text),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
