import 'package:material_ui/material_ui.dart';

import '../../core/lyrics.dart';
import '../../design/design.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';
import 'playback_sheets.dart';

/// Letra da faixa atual. Sincronizada (LRC): destaca a linha da vez e acompanha;
/// toque numa linha para ir até ali. Sem letra: convida a importar ou colar.
class LyricsPanel extends StatelessWidget {
  const LyricsPanel({super.key, required this.track, this.large = false});
  final Track track;

  /// Versos maiores (tela cheia no computador).
  final bool large;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final lyrics = app.lyricsOf(track);
        if (lyrics == null || lyrics.isEmpty) {
          return StateMessage(
            compact: true,
            icon: Icons.lyrics_outlined,
            title: 'Sem letra para esta música',
            message: 'Importe um arquivo .lrc ou cole o texto. A letra fica salva só neste aparelho.',
            actions: [
              AppButton(
                icon: Icons.add_rounded,
                label: 'Adicionar letra',
                compact: true,
                onPressed: () => showLyricsEditor(context, track),
              ),
            ],
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            lyrics.synced
                ? _SyncedLyrics(lyrics: lyrics, fontSize: large ? 36 : 26)
                : _PlainLyrics(lyrics: lyrics),
            Positioned(
              right: 0,
              bottom: 0,
              child: IconAction(
                tooltip: 'Editar letra',
                icon: Icons.edit_outlined,
                filled: true,
                color: Tone.text,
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
          style: Type.h3.copyWith(height: 1.6, fontWeight: FontWeight.w500),
        ),
      ),
    );
  }
}

class _SyncedLyrics extends StatefulWidget {
  const _SyncedLyrics({required this.lyrics, required this.fontSize});
  final Lyrics lyrics;
  final double fontSize;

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
      final reduce = Motion.reduced(context);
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
                Pressable(
                  key: _keys[i],
                  onTap: () => handler.seek(lines[i].time),
                  scale: 0.98,
                  builder: (context, st) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: AnimatedDefaultTextStyle(
                      duration: Motion.of(context, Motion.base),
                      curve: Motion.out,
                      style: Type.h2.copyWith(
                        fontSize: widget.fontSize,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: i == active
                            ? Tone.text
                            : (st.hovered ? Tone.textDim : Tone.textMute),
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
