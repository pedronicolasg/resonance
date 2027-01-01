import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import 'lyrics_panel.dart';
import 'playback_sheets.dart';

/// Trechinho da letra na tela "Tocando": o verso da vez, o seguinte e o botão
/// de maximizar. Sem letra, convida a adicionar.
class LyricsPeek extends StatelessWidget {
  const LyricsPeek({super.key, required this.track, required this.onExpand});
  final Track track;
  final VoidCallback onExpand;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final lyrics = app.lyricsOf(track);
        final has = lyrics != null && !lyrics.isEmpty;
        Widget card(Widget body) => Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(Sp.x4, Sp.x1, Sp.x2, Sp.x3),
          decoration: ShapeDecoration(
            color: Tone.white(0.08),
            shape: RoundedSuperellipseBorder(
              borderRadius: BorderRadius.circular(Rad.lg),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: Eyebrow('Letra')),
                  IconAction(
                    dense: true,
                    size: 18,
                    color: Tone.text,
                    icon: has ? Icons.open_in_full_rounded : Icons.add_rounded,
                    tooltip: has ? 'Maximizar letra' : 'Adicionar letra',
                    onPressed: has
                        ? onExpand
                        : () => showLyricsEditor(context, track),
                  ),
                ],
              ),
              body,
            ],
          ),
        );

        Widget verses(String now, String next) => AnimatedSwitcher(
          duration: Motion.of(context, Motion.base),
          switchInCurve: Motion.out,
          layoutBuilder: (cur, prev) =>
              Stack(alignment: Alignment.centerLeft, children: [...prev, ?cur]),
          child: SizedBox(
            key: ValueKey('$now\n$next'),
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  now,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.h3.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  next,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Type.body.copyWith(color: Tone.white(0.55)),
                ),
              ],
            ),
          ),
        );

        if (!has) {
          return card(
            const Text('Sem letra para esta música.', style: Type.small),
          );
        }
        final lines = lyrics.lines;
        String text(int i) =>
            i < 0 || i >= lines.length || lines[i].text.isEmpty
            ? '♪'
            : lines[i].text;
        return Pressable(
          onTap: onExpand,
          container: true,
          semanticLabel: 'Letra',
          scale: 0.99,
          focusRadius: Rad.lg,
          builder: (context, st) => card(
            !lyrics.synced
                ? verses(text(0), lines.length > 1 ? text(1) : '')
                : StreamBuilder<Duration>(
                    stream: app.handler.positionStream,
                    builder: (context, snap) {
                      final i = lyrics.activeIndex(snap.data ?? Duration.zero);
                      return verses(text(i), text(i + 1));
                    },
                  ),
          ),
        );
      },
    );
  }
}

/// A letra tomando a tela: título e artista pequenos no alto, ao centro, e o
/// botão para voltar à capa. O fundo com as cores da capa fica com quem chama.
class LyricsStage extends StatelessWidget {
  const LyricsStage({
    super.key,
    required this.track,
    required this.onCollapse,
    this.footer,
    this.large = false,
  });
  final Track track;
  final VoidCallback onCollapse;

  /// Controles de reprodução (no celular).
  final Widget? footer;

  /// Letra maior, para a janela do computador.
  final bool large;

  @override
  Widget build(BuildContext context) {
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.x2, Sp.x2, Sp.x1),
          child: Row(
            children: [
              const SizedBox(width: 44),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Type.title,
                    ),
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: Type.small,
                    ),
                  ],
                ),
              ),
              IconAction(
                tooltip: 'Minimizar letra',
                icon: Icons.close_fullscreen_rounded,
                size: 20,
                color: Tone.text,
                onPressed: onCollapse,
              ),
            ],
          ),
        ),
        Expanded(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: gut),
                child: LyricsPanel(
                  key: ValueKey('lyrics-${track.key}'),
                  track: track,
                  large: large,
                ),
              ),
            ),
          ),
        ),
        ?footer,
      ],
    );
  }
}
