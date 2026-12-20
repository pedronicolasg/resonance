import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
import '../../state/app_scope.dart';
import '../screens/collection_screen.dart';
import '../screens/edit_track_screen.dart';
import 'media.dart';

/// Ações de uma faixa em uma folha (padrão para ações de contexto).
Future<void> showTrackActions(
  BuildContext context,
  Track track, {
  String? removeLabel,
  VoidCallback? onRemove,
}) {
  final app = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String m) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));
  return showAppSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final fav = app.isFavorite(track);
      Widget item(IconData icon, String label, VoidCallback onTap) =>
          ActionTile(
            icon: icon,
            label: label,
            onTap: () {
              Navigator.of(sheet).pop();
              onTap();
            },
          );
      return SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(Sp.x6, 0, Sp.x6, Sp.x4),
                child: Row(
                  children: [
                    CoverArt(track: track, size: 56, radius: 12),
                    const SizedBox(width: Sp.x4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Type.title,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${track.artist} · ${track.album}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: Type.small,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(indent: Sp.x6, endIndent: Sp.x6),
              const SizedBox(height: Sp.x2),
              item(Icons.skip_next_rounded, 'Tocar a seguir', () {
                app.handler.playNext(track);
                say('Vai tocar a seguir');
              }),
              item(Icons.queue_music_rounded, 'Adicionar à fila', () {
                app.handler.enqueueTrack(track);
                say('Adicionada à fila');
              }),
              item(
                Icons.playlist_add_rounded,
                'Adicionar à playlist',
                () => showAddToPlaylist(context, [track.key]),
              ),
              item(
                fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                fav ? 'Remover dos favoritos' : 'Adicionar aos favoritos',
                () => app.toggleFavorite(track),
              ),
              item(
                Icons.person_outline_rounded,
                'Ir para o artista',
                () => openArtist(context, track.artist),
              ),
              item(
                Icons.album_outlined,
                'Ir para o álbum',
                () => openAlbum(context, track.album),
              ),
              item(
                Icons.edit_outlined,
                'Editar informações',
                () => openEditTrack(context, track),
              ),
              if (onRemove != null && removeLabel != null)
                item(
                  Icons.remove_circle_outline_rounded,
                  removeLabel,
                  onRemove,
                ),
              const SizedBox(height: Sp.x2),
            ],
          ),
        ),
      );
    },
  );
}

/// Escolhe uma playlist (ou cria uma nova) e adiciona as faixas.
Future<void> showAddToPlaylist(BuildContext context, List<String> keys) async {
  final app = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final choice = await showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(sheet).height * 0.7,
        ),
        child: ListenableBuilder(
          listenable: app,
          builder: (context, _) => ListView(
            shrinkWrap: true,
            children: [
              const SheetTitle('Adicionar à playlist'),
              ActionTile(
                icon: Icons.add_rounded,
                label: 'Nova playlist',
                onTap: () => Navigator.of(sheet).pop('__new__'),
              ),
              for (final p in app.playlists)
                ActionTile(
                  icon: Icons.queue_music_rounded,
                  label: p.name,
                  subtitle: '${p.keys.length} músicas',
                  onTap: () => Navigator.of(sheet).pop(p.id),
                ),
              const SizedBox(height: Sp.x2),
            ],
          ),
        ),
      ),
    ),
  );
  if (choice == null || !context.mounted) return;
  String? name;
  var id = choice;
  if (choice == '__new__') {
    name = await promptName(context, title: 'Nova playlist', action: 'Criar');
    if (name == null) return;
    id = (await app.createPlaylist(name)).id;
  }
  final added = await app.addToPlaylist(id, keys);
  final label = app.playlistById(id)?.name ?? '';
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          added == 0
              ? 'Já estava em $label'
              : '$added ${added == 1 ? 'música adicionada' : 'músicas adicionadas'} a $label',
        ),
      ),
    );
}

/// Pede um nome (criar/renomear playlist). Null se cancelado.
Future<String?> promptName(
  BuildContext context, {
  required String title,
  required String action,
  String initial = '',
}) => showNamePrompt(context, title: title, action: action, initial: initial);
