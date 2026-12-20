import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import 'media.dart';

/// Capa de coleção: uma capa só ou, com 4 faixas de capas diferentes, um mosaico 2×2.
class CollectionCover extends StatelessWidget {
  const CollectionCover({
    super.key,
    required this.tracks,
    required this.size,
    this.radius = Rad.lg,
    this.icon,
  });
  final List<Track> tracks;
  final double size;
  final double radius;

  /// Ícone sobre a capa vazia (listas automáticas).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (tracks.isEmpty) {
      return Container(
        width: size,
        height: size,
        decoration: ShapeDecoration(
          color: Tone.s3,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
            side: const BorderSide(color: Tone.line),
          ),
        ),
        child: icon == null
            ? null
            : Icon(icon, size: size * 0.34, color: Tone.textDim),
      );
    }
    final albums = <String>{};
    final distinct = [
      for (final t in tracks)
        if (albums.add(t.album)) t,
    ];
    if (distinct.length < 4) {
      return CoverArt(track: tracks.first, size: size, radius: radius);
    }
    final half = size / 2;
    final inner = radius * 0.5;
    return SizedBox(
      width: size,
      height: size,
      child: ClipPath(
        clipper: ShapeBorderClipper(
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(radius),
          ),
        ),
        child: Wrap(
          children: [
            for (final t in distinct.take(4))
              CoverArt(track: t, size: half, radius: inner * 0),
          ],
        ),
      ),
    );
  }
}

/// Cabeçalho de álbum, artista ou playlist: capa grande, título, resumo e ações.
class CollectionHero extends StatelessWidget {
  const CollectionHero({
    super.key,
    required this.cover,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.meta,
    this.actions = const [],
    this.coverSize,
    this.hero = false,
  });

  /// Construtor da capa (recebe o tamanho calculado).
  final Widget Function(double size) cover;
  final String title;
  final String? eyebrow;
  final String? subtitle;
  final String? meta;
  final List<Widget> actions;
  final double? coverSize;
  final bool hero;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= 640;
        final size = coverSize ?? (wide ? 208.0 : 132.0);
        final gut = gutterFor(MediaQuery.sizeOf(context).width);
        final titleStyle = wide ? Type.display.copyWith(fontSize: 40) : Type.h1;
        final text = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (eyebrow != null) ...[
              Eyebrow(eyebrow!),
              const SizedBox(height: 8),
            ],
            Semantics(
              header: true,
              child: Text(
                title,
                maxLines: wide ? 3 : 4,
                overflow: TextOverflow.ellipsis,
                style: titleStyle,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Type.title.copyWith(
                  color: Tone.textDim,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            if (meta != null) ...[
              const SizedBox(height: 4),
              Text(meta!, style: Type.mono),
            ],
          ],
        );
        final actionRow = actions.isEmpty
            ? null
            : Wrap(spacing: 10, runSpacing: 10, children: actions);
        return Reveal(
          child: Padding(
            padding: EdgeInsets.fromLTRB(gut, Sp.x2, gut, Sp.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    cover(size),
                    SizedBox(width: wide ? Sp.x8 : Sp.x4),
                    Expanded(child: text),
                  ],
                ),
                if (actionRow != null) ...[
                  const SizedBox(height: Sp.x5),
                  actionRow,
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}
