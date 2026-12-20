import 'package:material_ui/material_ui.dart';

import '../../data/collections.dart';
import '../../data/track.dart';
import '../../design/design.dart';
import 'media.dart';

/// Cartão de capa com título e legenda. No mouse, o botão de tocar aparece ao
/// passar por cima. [round] deixa a capa redonda (artistas).
class CoverCard extends StatelessWidget {
  const CoverCard({
    super.key,
    required this.track,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.onPlay,
    this.round = false,
    this.selected = false,
    this.onSecondaryTap,
  });

  final Track? track;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final VoidCallback? onPlay;
  final VoidCallback? onSecondaryTap;
  final bool round;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      onSecondaryTap: onSecondaryTap,
      onLongPress: onSecondaryTap,
      semanticLabel: '$title, $subtitle',
      scale: 0.97,
      focusRadius: Rad.lg,
      builder: (context, st) => Padding(
        padding: const EdgeInsets.all(6),
        child: Column(
          crossAxisAlignment: round
              ? CrossAxisAlignment.center
              : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            LayoutBuilder(
              builder: (context, box) {
                final size = box.maxWidth;
                return SizedBox(
                  width: size,
                  height: size,
                  child: Stack(
                    children: [
                      AnimatedScale(
                        scale: st.hovered ? 1.025 : 1,
                        duration: Motion.of(context, Motion.base),
                        curve: Motion.out,
                        child: CoverArt(
                          track: track,
                          size: size,
                          radius: round ? size / 2 : Rad.lg,
                        ),
                      ),
                      if (onPlay != null)
                        Positioned(
                          right: round ? size * 0.08 : 10,
                          bottom: round ? size * 0.08 : 10,
                          child: AnimatedOpacity(
                            opacity: st.hovered || st.focused ? 1 : 0,
                            duration: Motion.of(context, Motion.fast),
                            child: AnimatedSlide(
                              offset: st.hovered || st.focused
                                  ? Offset.zero
                                  : const Offset(0, 0.2),
                              duration: Motion.of(context, Motion.base),
                              curve: Motion.out,
                              child: ExcludeFocus(
                                excluding: !(st.hovered || st.focused),
                                child: PlayButton(
                                  size: 44,
                                  playing: false,
                                  accent: true,
                                  onPressed: onPlay!,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: Sp.x3),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: round ? TextAlign.center : TextAlign.start,
              style: Type.title.copyWith(fontSize: 14.5),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: round ? TextAlign.center : TextAlign.start,
              style: Type.small.copyWith(fontSize: 12.5),
            ),
          ],
        ),
      ),
    );
  }
}

String countLabel(int n) => '$n ${n == 1 ? 'música' : 'músicas'}';

/// Linha de artista: capa redonda, nome e resumo.
class ArtistRow extends StatelessWidget {
  const ArtistRow({super.key, required this.group, required this.onTap});
  final TrackGroup group;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      semanticLabel: group.name,
      scale: 0.985,
      builder: (context, st) => AnimatedContainer(
        duration: Motion.of(context, Motion.fast),
        margin: const EdgeInsets.symmetric(horizontal: Sp.x2, vertical: 1),
        padding: const EdgeInsets.symmetric(horizontal: Sp.x2, vertical: 6),
        constraints: const BoxConstraints(minHeight: 64),
        decoration: ShapeDecoration(
          color: st.hovered ? Tone.white(0.05) : Colors.transparent,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Rad.md),
          ),
        ),
        child: Row(
          children: [
            CoverArt(track: group.cover, size: 52, radius: 26),
            const SizedBox(width: Sp.x4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.title,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${group.subtitle} · ${countLabel(group.tracks.length)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Type.small,
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: Tone.textMute),
          ],
        ),
      ),
    );
  }
}

/// Prateleira horizontal de cartões, alinhada à margem da tela.
class Shelf extends StatelessWidget {
  const Shelf({
    super.key,
    required this.itemCount,
    required this.itemBuilder,
    this.cardWidth = 148,
    this.captionHeight = 56,
  });

  final int itemCount;
  final Widget Function(BuildContext, int) itemBuilder;
  final double cardWidth;

  /// Altura reservada ao título e à legenda sob a capa.
  final double captionHeight;

  @override
  Widget build(BuildContext context) {
    final gut = gutterFor(MediaQuery.sizeOf(context).width);
    final scale = (MediaQuery.textScalerOf(context).scale(14) / 14).clamp(
      1.0,
      1.8,
    );
    return SizedBox(
      height: cardWidth + captionHeight * scale + 12,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: gut - 6),
        itemCount: itemCount,
        itemBuilder: (context, i) => SizedBox(
          width: cardWidth + 12,
          child: Reveal(index: i, dy: 0, child: itemBuilder(context, i)),
        ),
      ),
    );
  }
}
