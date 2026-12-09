import 'package:material_ui/material_ui.dart';

import '../../core/theme.dart';
import '../../data/track.dart';
import '../../state/app_scope.dart';
import 'track_sheets.dart';

/// Barra do modo de seleção: ações em lote para as faixas marcadas.
class SelectionBar extends StatelessWidget {
  const SelectionBar({
    super.key,
    required this.count,
    required this.total,
    required this.tracks,
    required this.onSelectAll,
    required this.onClose,
  });
  final int count;
  final int total;
  final List<Track> tracks;
  final VoidCallback onSelectAll;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.rt;

    void say(String m) => showMessage(context, m);
    String plural(int n) => n == 1 ? '1 música' : '$n músicas';

    return Material(
      color: c.surfaceHigh,
      child: SizedBox(
        height: 56,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Cancelar seleção',
              icon: const Icon(Icons.close_rounded),
              onPressed: onClose,
            ),
            Expanded(
              child: Text(
                count == 1 ? '1 selecionada' : '$count selecionadas',
                style: context.tt.titleMedium,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              tooltip: 'Selecionar todas',
              icon: const Icon(Icons.select_all_rounded),
              onPressed: count == total ? null : onSelectAll,
            ),
            IconButton(
              tooltip: 'Adicionar à playlist',
              icon: const Icon(Icons.playlist_add_rounded),
              onPressed: () async {
                await showAddToPlaylist(context, [
                  for (final t in tracks) t.key,
                ]);
                onClose();
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais ações',
              onSelected: (v) {
                switch (v) {
                  case 'next':
                    app.handler.playNextAll(tracks);
                    say('${plural(tracks.length)} vão tocar a seguir');
                  case 'queue':
                    app.handler.enqueueAll(tracks);
                    say('${plural(tracks.length)} adicionadas à fila');
                  case 'fav':
                    app.addFavorites(tracks);
                    say('${plural(tracks.length)} nos favoritos');
                }
                onClose();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'next', child: Text('Tocar a seguir')),
                PopupMenuItem(value: 'queue', child: Text('Adicionar à fila')),
                PopupMenuItem(value: 'fav', child: Text('Favoritar')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
