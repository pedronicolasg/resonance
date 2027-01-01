import 'package:material_ui/material_ui.dart';

import '../../data/collections.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../shell/shell_nav.dart';
import '../widgets/cards.dart';
import '../widgets/collection_hero.dart';
import '../widgets/detail_bar.dart';
import '../widgets/media.dart';
import '../widgets/track_row.dart';

enum CollectionKind { album, artist }

void openAlbum(BuildContext context, String name) =>
    _open(context, CollectionKind.album, name);
void openArtist(BuildContext context, String name) =>
    _open(context, CollectionKind.artist, name);

void _open(BuildContext context, CollectionKind kind, String name) {
  ShellNav.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => CollectionScreen(kind: kind, name: name),
    ),
  );
}

/// Tela de um álbum ou de um artista: capa, resumo e as faixas.
class CollectionScreen extends StatelessWidget {
  const CollectionScreen({super.key, required this.kind, required this.name});
  final CollectionKind kind;
  final String name;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    return ListenableBuilder(
      listenable: app,
      builder: (context, _) {
        final isAlbum = kind == CollectionKind.album;
        final group = isAlbum ? app.albumNamed(name) : app.artistNamed(name);
        if (group == null) {
          return Scaffold(
            appBar: detailBar(context),
            body: const StateMessage(
              icon: Icons.music_off_outlined,
              title: 'Não encontrado',
              message: 'Essas músicas não estão mais na pasta Music.',
            ),
          );
        }
        final tracks = group.tracks;
        final minutes = group.total.inMinutes;
        final summary =
            '${countLabel(tracks.length)} · '
            '${minutes < 1 ? 'menos de 1 min' : '$minutes min'}';
        final albums = isAlbum
            ? const <TrackGroup>[]
            : knownGroups(groupAlbums(tracks));
        final header = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CollectionHero(
              eyebrow: isAlbum ? 'Álbum' : 'Artista',
              title: group.name,
              subtitle: group.subtitle,
              meta: summary,
              cover: (size) => CoverArt(
                track: group.cover,
                size: size,
                radius: isAlbum ? Rad.lg : size / 2,
              ),
              actions: [
                AppButton(
                  icon: Icons.play_arrow_rounded,
                  label: 'Reproduzir',
                  onPressed: () => app.playAll(tracks),
                ),
                AppButton(
                  icon: Icons.shuffle_rounded,
                  label: 'Aleatório',
                  style: AppButtonStyle.outline,
                  onPressed: () => app.playAll(tracks, shuffle: true),
                ),
              ],
            ),
            if (albums.length > 1) ...[
              const SectionHeader(
                title: 'Álbuns',
                padding: EdgeInsets.fromLTRB(Sp.x5, Sp.x2, Sp.x5, Sp.x2),
              ),
              Shelf(
                itemCount: albums.length,
                itemBuilder: (context, i) => CoverCard(
                  track: albums[i].cover,
                  title: albums[i].name,
                  subtitle: countLabel(albums[i].tracks.length),
                  onTap: () => openAlbum(context, albums[i].name),
                ),
              ),
              const SectionHeader(
                title: 'Músicas',
                padding: EdgeInsets.fromLTRB(Sp.x5, Sp.x4, Sp.x5, Sp.x1),
              ),
            ],
          ],
        );
        return Scaffold(
          appBar: detailBar(context),
          body: ContentWidth(
            max: 960,
            child: TrackListView(
              tracks: tracks,
              header: header,
              numbered: isAlbum,
            ),
          ),
        );
      },
    );
  }
}
