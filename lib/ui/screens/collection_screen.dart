import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../state/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/track_row.dart';

enum CollectionKind { album, artist }

void openAlbum(BuildContext context, String name) =>
    _open(context, CollectionKind.album, name);
void openArtist(BuildContext context, String name) =>
    _open(context, CollectionKind.artist, name);

void _open(BuildContext context, CollectionKind kind, String name) {
  Navigator.of(context).push(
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
        final group = kind == CollectionKind.album
            ? app.albumNamed(name)
            : app.artistNamed(name);
        if (group == null) {
          return Scaffold(
            appBar: AppBar(),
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
            '${tracks.length} ${tracks.length == 1 ? 'música' : 'músicas'}, '
            '${minutes < 1 ? 'menos de 1 min' : '$minutes min'}';
        final header = Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  CoverArt(track: group.cover, size: 112, cut: 22),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          group.name,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: context.tt.headlineSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          kind == CollectionKind.album
                              ? group.subtitle
                              : group.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.tt.titleSmall!.copyWith(
                            color: context.rt.textDim,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(summary, style: context.tt.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: () => app.playAll(tracks),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Reproduzir'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => app.playAll(tracks, shuffle: true),
                    icon: const Icon(Icons.shuffle_rounded),
                    label: const Text('Aleatório'),
                  ),
                ],
              ),
            ],
          ),
        );
        return Scaffold(
          appBar: AppBar(),
          body: TrackListView(tracks: tracks, header: header),
        );
      },
    );
  }
}
