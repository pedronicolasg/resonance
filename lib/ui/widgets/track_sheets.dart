import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';
import '../screens/collection_screen.dart';
import '../screens/edit_track_screen.dart';
import 'common.dart';

void _snack(BuildContext context, String msg) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

/// Ações de uma faixa em uma bottom sheet (padrão Material para ações de contexto).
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
  return showAdaptiveSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final fav = app.isFavorite(track);
      Widget item(IconData icon, String label, VoidCallback onTap) => ListTile(
        leading: Icon(icon),
        title: Text(label),
        minTileHeight: 52,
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
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Row(
                  children: [
                    CoverArt(track: track, size: 52, cut: 10),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sheet.tt.titleMedium,
                          ),
                          Text(
                            '${track.artist} · ${track.album}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: sheet.tt.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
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
              const SizedBox(height: 8),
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
  final choice = await showAdaptiveSheet<String>(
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
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text(
                  'Adicionar à playlist',
                  style: context.tt.titleLarge,
                ),
              ),
              ListTile(
                leading: const Icon(Icons.add_rounded),
                title: const Text('Nova playlist'),
                minTileHeight: 56,
                onTap: () => Navigator.of(sheet).pop('__new__'),
              ),
              for (final p in app.playlists)
                ListTile(
                  leading: const Icon(Icons.queue_music_rounded),
                  title: Text(
                    p.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text('${p.keys.length} músicas'),
                  minTileHeight: 56,
                  onTap: () => Navigator.of(sheet).pop(p.id),
                ),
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
}) {
  final ctrl = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 60,
        decoration: const InputDecoration(labelText: 'Nome'),
        onSubmitted: (v) =>
            Navigator.of(dialog).pop(v.trim().isEmpty ? null : v.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialog).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final v = ctrl.text.trim();
            Navigator.of(dialog).pop(v.isEmpty ? null : v);
          },
          child: Text(action),
        ),
      ],
    ),
  );
}

/// Feedback curto reutilizável.
void showMessage(BuildContext context, String msg) => _snack(context, msg);
