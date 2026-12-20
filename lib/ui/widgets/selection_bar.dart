import 'package:material_ui/material_ui.dart';

import '../../data/track.dart';
import '../../design/design.dart';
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

    void say(String m) => showMessage(context, m);
    String plural(int n) => n == 1 ? '1 música' : '$n músicas';

    return Padding(
      padding: const EdgeInsets.fromLTRB(Sp.x2, Sp.x1, Sp.x2, Sp.x2),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: Sp.x1),
        decoration: ShapeDecoration(
          color: Tone.s3,
          shape: RoundedSuperellipseBorder(
            borderRadius: BorderRadius.circular(Rad.lg),
            side: const BorderSide(color: Tone.lineStrong),
          ),
        ),
        child: Row(
          children: [
            IconAction(
              tooltip: 'Cancelar seleção',
              icon: Icons.close_rounded,
              onPressed: onClose,
              color: Tone.text,
            ),
            Expanded(
              child: Text(
                count == 1 ? '1 selecionada' : '$count selecionadas',
                style: Type.title.copyWith(color: Tone.accent),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconAction(
              tooltip: 'Selecionar todas',
              icon: Icons.select_all_rounded,
              onPressed: count == total ? null : onSelectAll,
              color: Tone.text,
            ),
            IconAction(
              tooltip: 'Adicionar à playlist',
              icon: Icons.playlist_add_rounded,
              color: Tone.text,
              onPressed: () async {
                await showAddToPlaylist(context, [
                  for (final t in tracks) t.key,
                ]);
                onClose();
              },
            ),
            PopupMenuButton<String>(
              tooltip: 'Mais ações',
              icon: const Icon(Icons.more_horiz_rounded),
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
              itemBuilder: (_) => [
                menuItem('next', 'Tocar a seguir', Icons.skip_next_rounded),
                menuItem(
                  'queue',
                  'Adicionar à fila',
                  Icons.queue_music_rounded,
                ),
                menuItem('fav', 'Favoritar', Icons.favorite_border_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
