import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../data/track.dart';
import '../state/app_scope.dart';
import '../ui/screens/edit_track_screen.dart';
import '../ui/screens/equalizer_screen.dart';
import '../ui/screens/song_picker_screen.dart';
import '../ui/widgets/track_sheets.dart';
import 'desktop_nav.dart';

/// Abre uma tela do app dentro de uma caixa de diálogo (no desktop elas não ocupam a janela toda).
Future<void> _showScreenDialog(
  BuildContext context,
  Widget screen, {
  double width = 560,
  double height = 720,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialog) {
      final size = MediaQuery.sizeOf(dialog);
      return Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: width,
          height: height.clamp(320, size.height - 80).toDouble(),
          child: Stack(
            children: [
              screen,
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  tooltip: 'Fechar',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(dialog).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Future<void> showEditTrackDialog(BuildContext context, Track track) =>
    _showScreenDialog(context, EditTrackScreen(trackKey: track.key));

Future<void> showEqualizerDialog(BuildContext context) => _showScreenDialog(
  context,
  const EqualizerScreen(),
  width: 560,
  height: 640,
);

Future<void> showSongPickerDialog(BuildContext context, String playlistId) =>
    _showScreenDialog(
      context,
      SongPickerScreen(playlistId: playlistId),
      width: 640,
      height: 760,
    );

/// Mostra o arquivo no Explorer, Finder ou gerenciador de arquivos.
Future<void> revealInFolder(Track track) async {
  try {
    final path = Uri.parse(track.uri).toFilePath();
    if (Platform.isWindows) {
      await Process.run('explorer', ['/select,$path']);
    } else if (Platform.isMacOS) {
      await Process.run('open', ['-R', path]);
    } else {
      await Process.run('xdg-open', [File(path).parent.path]);
    }
  } catch (_) {}
}

/// Menu de contexto de uma ou mais faixas, aberto na posição do mouse.
Future<void> showDesktopTrackMenu(
  BuildContext context,
  Offset position,
  List<Track> tracks, {
  String? removeLabel,
  VoidCallback? onRemove,
}) async {
  if (tracks.isEmpty) return;
  final app = AppScope.of(context);
  final nav = DesktopScope.of(context);
  final single = tracks.length == 1;
  final first = tracks.first;
  final fav = single && app.isFavorite(first);

  PopupMenuItem<String> item(String value, IconData icon, String label) =>
      PopupMenuItem(
        value: value,
        height: 38,
        child: Row(
          children: [
            Icon(icon, size: 18, color: context.rt.textDim),
            const SizedBox(width: 12),
            Flexible(
              child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      );

  final choice = await showMenu<String>(
    context: context,
    position: RelativeRect.fromLTRB(
      position.dx,
      position.dy,
      position.dx,
      position.dy,
    ),
    items: [
      item('play', Icons.play_arrow_rounded, 'Reproduzir'),
      item('next', Icons.skip_next_rounded, 'Tocar a seguir'),
      item('queue', Icons.queue_music_rounded, 'Adicionar à fila'),
      item('playlist', Icons.playlist_add_rounded, 'Adicionar à playlist…'),
      const PopupMenuDivider(),
      item(
        'fav',
        fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
        fav ? 'Remover dos favoritos' : 'Favoritar',
      ),
      if (single) ...[
        item('artist', Icons.person_outline_rounded, 'Ir para o artista'),
        item('album', Icons.album_outlined, 'Ir para o álbum'),
        item('edit', Icons.edit_outlined, 'Editar informações'),
        item('reveal', Icons.folder_open_rounded, 'Mostrar na pasta'),
      ],
      if (onRemove != null && removeLabel != null) ...[
        const PopupMenuDivider(),
        item('remove', Icons.remove_circle_outline_rounded, removeLabel),
      ],
    ],
  );
  if (choice == null || !context.mounted) return;
  String plural(int n) => n == 1 ? '1 música' : '$n músicas';
  switch (choice) {
    case 'play':
      await app.playList(tracks, 0);
    case 'next':
      app.handler.playNextAll(tracks);
      showMessage(
        context,
        '${plural(tracks.length)} ${tracks.length == 1 ? 'vai' : 'vão'} tocar a seguir',
      );
    case 'queue':
      app.handler.enqueueAll(tracks);
      showMessage(
        context,
        '${plural(tracks.length)} ${tracks.length == 1 ? 'adicionada' : 'adicionadas'} à fila',
      );
    case 'playlist':
      await showAddToPlaylist(context, [for (final t in tracks) t.key]);
    case 'fav':
      if (single) {
        await app.toggleFavorite(first);
      } else {
        await app.addFavorites(tracks);
        if (context.mounted) {
          showMessage(context, '${plural(tracks.length)} nos favoritos');
        }
      }
    case 'artist':
      nav.openArtist(first.artist);
    case 'album':
      nav.openAlbum(first.album);
    case 'edit':
      await showEditTrackDialog(context, first);
    case 'reveal':
      await revealInFolder(first);
    case 'remove':
      onRemove?.call();
  }
}
